import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/overlaps.dart';
import '../../logic/sorting.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/badges.dart';
import '../widgets/task_actions.dart';
import 'task_edit_screen.dart';

/// Pending tasks, sorted by two keys the user picks (saved between visits).
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = state.now;
    final plan = state.plan;
    final tasks = state.pendingTasks();
    final suggestions = state.dropSuggestions;
    final overlaps = state.overlaps;
    final overlapCount = overlaps.length;

    return Scaffold(
      body: CustomScrollView(slivers: [
        const SliverToBoxAdapter(child: _SortBar()),
        if (overlapCount > 0)
          SliverToBoxAdapter(
            child: Card(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              color: AppTheme.overlapColor.withValues(alpha: 0.12),
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: AppTheme.overlapColor),
                title: Text('$overlapCount task${overlapCount == 1 ? '' : 's'} overlap in time'),
                subtitle: const Text('Change a start time or duration to fix it'),
              ),
            ),
          ),
        if (suggestions.isNotEmpty)
          SliverToBoxAdapter(
            child: Card(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.lightbulb_outline),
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
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('No tasks. Tap + to add one.', textAlign: TextAlign.center),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.only(top: 8, bottom: 88),
            sliver: SliverList.builder(
              itemCount: tasks.length,
              itemBuilder: (context, i) {
                final t = tasks[i];
                return TaskTile(
                  task: t,
                  now: now,
                  score: state.scoreOf(t),
                  atRisk: plan.isAtRisk(t.id),
                  plannedFinish: plan.finishTimes[t.id],
                  overlaps: overlaps[t.id] ?? const [],
                );
              },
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

/// "Sort by [Time] then [Priority score]" + info button for the score.
class _SortBar extends StatelessWidget {
  const _SortBar();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final primary = state.sortPrimary;
    final secondary = state.sortSecondary;
    final small = Theme.of(context).textTheme.bodySmall;

    DropdownButton<TaskSort> picker(TaskSort value, ValueChanged<TaskSort> onChanged,
            {TaskSort? exclude}) =>
        DropdownButton<TaskSort>(
          value: value,
          isDense: true,
          underline: const SizedBox(),
          items: [
            for (final s in TaskSort.values)
              if (s != exclude) DropdownMenuItem(value: s, child: Text(s.label)),
          ],
          onChanged: (v) => v == null ? null : onChanged(v),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(children: [
        const Icon(Icons.sort, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
            Text('Sort by', style: small),
            picker(primary, (p) {
              // Keep the two keys different.
              final s = p == secondary ? primary : secondary;
              state.setSort(p, s);
            }),
            Text('then', style: small),
            picker(secondary, (s) => state.setSort(primary, s), exclude: primary),
          ]),
        ),
        IconButton(
          tooltip: 'How the priority score works',
          icon: const Icon(Icons.info_outline),
          onPressed: () => showScoreInfo(context, null, null),
        ),
      ]),
    );
  }
}

Future<void> openTaskEditor(BuildContext context, [Task? task]) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TaskEditScreen(task: task)),
    );

class TaskTile extends StatelessWidget {
  final Task task;
  final DateTime now;
  final int score;
  final bool atRisk;
  final DateTime? plannedFinish;
  final List<Overlap> overlaps;

  const TaskTile({
    super.key,
    required this.task,
    required this.now,
    required this.score,
    this.atRisk = false,
    this.plannedFinish,
    this.overlaps = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = context.read<AppState>();
    final overdue = task.isOverdue(now);
    final dueColor = overdue || atRisk ? AppTheme.atRiskColor : theme.colorScheme.onSurfaceVariant;

    final details = <String>[
      if (task.hasFixedStart)
        'Starts ${formatDeadline(task.startAt!, now)}'
      else
        formatMinutes(task.plannedMinutes),
      if (task.hasFixedStart) formatMinutes(task.plannedMinutes),
      if (task.hasWindow)
        'between ${formatDeadline(task.earliestStart!, now)} and ${formatDeadline(task.deadline, now)}',
      if (!task.allowSplit && !task.hasFixedStart) 'one block',
      'importance ${task.importance}/5',
      if (task.postponeCount > 0) 'postponed ${task.postponeCount}×',
    ];

    return ListTile(
      leading: IconButton(
        tooltip: 'Mark done',
        icon: Icon(Icons.radio_button_unchecked, color: AppTheme.scoreColor(score)),
        onPressed: () => completeTaskFlow(context, task),
      ),
      title: Row(children: [
        if (overlaps.isNotEmpty) ...[
          const Icon(Icons.warning_amber_rounded, size: 18, color: AppTheme.overlapColor),
          const SizedBox(width: 4),
        ],
        Expanded(child: Text(task.title)),
        const SizedBox(width: 8),
        ScoreBadge(task: task, score: score, breakdown: state.scoreBreakdownOf(task)),
      ]),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(
            child: Text(
              '${overdue ? 'Overdue · ' : ''}Due ${formatDeadline(task.deadline, now)}',
              style: TextStyle(color: dueColor),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (task.recurrence.isRecurring) ...[
            const SizedBox(width: 6),
            Icon(Icons.repeat, size: 14, color: theme.colorScheme.onSurfaceVariant),
          ],
          if (task.reminderMinutesBefore != null) ...[
            const SizedBox(width: 4),
            Icon(Icons.notifications_none, size: 14, color: theme.colorScheme.onSurfaceVariant),
          ],
        ]),
        Text(details.join(' · ')),
        if (overlaps.isNotEmpty) OverlapWarning(overlaps: overlaps),
        if (atRisk && !overdue)
          Text(
            plannedFinish == null
                ? (task.allowSplit
                    ? "Won't fit in your schedule"
                    : 'No free block of ${formatMinutes(task.plannedMinutes)} · allow splitting?')
                : 'Will finish ${formatDeadline(plannedFinish!, now)} — after deadline',
            style: const TextStyle(color: AppTheme.atRiskColor),
          ),
      ]),
      isThreeLine: true,
      onTap: () => openTaskEditor(context, task),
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
          case 'drop':
            await dropTaskFlow(context, task);
          case 'delete':
            await state.deleteTask(task.id);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'done', child: Text('Mark done')),
        PopupMenuItem(value: 'more', child: Text('Taking longer…')),
        PopupMenuItem(value: 'postpone', child: Text('Postpone')),
        PopupMenuItem(value: 'edit', child: Text('Edit')),
        PopupMenuItem(value: 'drop', child: Text('Drop (keep in reports)')),
        PopupMenuItem(value: 'delete', child: Text('Delete for good')),
      ],
    );
  }
}
