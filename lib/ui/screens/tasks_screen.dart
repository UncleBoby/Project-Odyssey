import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/sorting.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/task_actions.dart';
import 'task_edit_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  TaskSort _sort = TaskSort.smart;
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = state.now;
    final plan = state.plan;
    final tasks = _showDone ? state.completedTasks : state.pendingTasks(_sort);
    final suggestions = _showDone ? const [] : state.dropSuggestions;

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final s in TaskSort.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s.label),
                          selected: !_showDone && _sort == s,
                          onSelected: (_) => setState(() {
                            _sort = s;
                            _showDone = false;
                          }),
                        ),
                      ),
                    FilterChip(
                      label: const Text('Done'),
                      selected: _showDone,
                      onSelected: (v) => setState(() => _showDone = v),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        if (suggestions.isNotEmpty)
          SliverToBoxAdapter(
            child: Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded),
                title: Text(plan.atRisk.isNotEmpty
                    ? '${plan.atRisk.length} task${plan.atRisk.length == 1 ? '' : 's'} won\'t fit before the deadline'
                    : 'Some tasks look stuck'),
                subtitle: const Text('Tap to see what you could drop'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showSuggestionsFlow(context),
              ),
            ),
          ),
        if (tasks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _showDone ? 'No finished tasks yet.' : 'No tasks. Tap + to add one.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.only(top: 8, bottom: 88),
            sliver: SliverList.builder(
              itemCount: tasks.length,
              itemBuilder: (context, i) => TaskTile(
                task: tasks[i],
                now: now,
                atRisk: plan.isAtRisk(tasks[i].id),
                plannedFinish: plan.finishTimes[tasks[i].id],
              ),
            ),
          ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openTaskEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Task'),
      ),
    );
  }
}

Future<void> openTaskEditor(BuildContext context, [Task? task]) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TaskEditScreen(task: task)),
    );

class TaskTile extends StatelessWidget {
  final Task task;
  final DateTime now;
  final bool atRisk;
  final DateTime? plannedFinish;

  const TaskTile({
    super.key,
    required this.task,
    required this.now,
    this.atRisk = false,
    this.plannedFinish,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overdue = task.isOverdue(now);
    final dueColor = overdue || atRisk ? AppTheme.atRiskColor : theme.colorScheme.onSurfaceVariant;

    final details = <String>[
      formatMinutes(task.plannedMinutes),
      if (task.isDone && task.actualMinutes != null) 'took ${formatMinutes(task.actualMinutes!)}',
      if (task.postponeCount > 0) 'postponed ${task.postponeCount}×',
    ];

    return ListTile(
      leading: task.isDone
          ? const Icon(Icons.check_circle, color: AppTheme.onTimeColor)
          : IconButton(
              tooltip: 'Mark done',
              icon: Icon(Icons.radio_button_unchecked, color: AppTheme.priorityColor(task.priority)),
              onPressed: () => completeTaskFlow(context, task),
            ),
      title: Text(task.title,
          style: task.isDone ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(
            child: Text(
              task.isDone
                  ? 'Done ${formatDeadline(task.completedAt!, now)}${task.finishedLate ? ' (late)' : ''}'
                  : '${overdue ? 'Overdue · ' : ''}Due ${formatDeadline(task.deadline, now)}',
              style: TextStyle(color: task.isDone ? null : dueColor),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (task.recurrence.isRecurring) ...[
            const SizedBox(width: 6),
            Icon(Icons.repeat, size: 14, color: theme.colorScheme.onSurfaceVariant),
          ],
          if (task.reminderMinutesBefore != null && task.isPending) ...[
            const SizedBox(width: 4),
            Icon(Icons.notifications_none, size: 14, color: theme.colorScheme.onSurfaceVariant),
          ],
        ]),
        Text(details.join(' · ')),
        if (atRisk && !overdue)
          Text(
            plannedFinish == null
                ? "Won't fit in your schedule"
                : 'Will finish ${formatDeadline(plannedFinish!, now)} — after deadline',
            style: const TextStyle(color: AppTheme.atRiskColor),
          ),
      ]),
      isThreeLine: true,
      onTap: task.isPending ? () => openTaskEditor(context, task) : null,
      trailing: _TaskMenu(task: task),
    );
  }
}

class _TaskMenu extends StatelessWidget {
  final Task task;
  const _TaskMenu({required this.task});

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return PopupMenuButton<String>(
      onSelected: (v) async {
        switch (v) {
          case 'done':
            await completeTaskFlow(context, task);
          case 'more':
            await addTimeFlow(context, task);
          case 'postpone':
            await postponeFlow(context, task);
          case 'edit':
            await openTaskEditor(context, task);
          case 'reopen':
            await state.reopenTask(task.id);
          case 'delete':
            await state.deleteTask(task.id);
        }
      },
      itemBuilder: (_) => task.isPending
          ? const [
              PopupMenuItem(value: 'done', child: Text('Mark done')),
              PopupMenuItem(value: 'more', child: Text('Taking longer…')),
              PopupMenuItem(value: 'postpone', child: Text('Postpone')),
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ]
          : const [
              PopupMenuItem(value: 'reopen', child: Text('Mark not done')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
    );
  }
}
