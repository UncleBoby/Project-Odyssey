import 'package:flutter/services.dart';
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
        const SliverToBoxAdapter(child: _SortPill()),
        if (overlapCount > 0)
          SliverToBoxAdapter(
            child: _PastelAlertCard(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              fill: AppTheme.warningFill,
              textColor: AppTheme.warningText,
              borderColor: AppTheme.warningBorder,
              icon: Icons.warning_amber_rounded,
              title: '$overlapCount task${overlapCount == 1 ? '' : 's'} overlap in time',
              subtitle: 'Change a start time or duration to fix it',
            ),
          ),
        if (suggestions.isNotEmpty)
          SliverToBoxAdapter(
            child: _PastelAlertCard(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              fill: AppTheme.dangerFill,
              textColor: AppTheme.dangerText,
              borderColor: AppTheme.dangerBorder,
              icon: Icons.lightbulb_outline,
              title: plan.atRisk.isNotEmpty
                  ? '${plan.atRisk.length} task${plan.atRisk.length == 1 ? '' : 's'} won\'t fit before the deadline'
                  : 'Some tasks look stuck',
              subtitle: 'Tap to see what you could drop',
              trailing: Icons.chevron_right,
              onTap: () => showSuggestionsFlow(context),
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 130),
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
      floatingActionButton: Padding(
        // Float the blue pill above the dock, clear of the scrolling cards.
        padding: const EdgeInsets.only(bottom: 68),
        child: _BlueFabPill(onPressed: () => openTaskEditor(context)),
      ),
    );
  }
}

/// Crisp Apple Blue "+ Task" pill floating above the dock.
class _BlueFabPill extends StatelessWidget {
  final VoidCallback onPressed;

  const _BlueFabPill({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, size: 20, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'Task',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Sort by [Time] then [Priority score]" — a clean white pill with a 1px
/// hairline border and a soft diffused shadow.
class _SortPill extends StatelessWidget {
  const _SortPill();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final primary = state.sortPrimary;
    final secondary = state.sortSecondary;
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final dark = theme.brightness == Brightness.dark;
    final borderColor = dark ? Colors.white.withValues(alpha: 0.08) : AppTheme.hairline;
    final shadowColor = dark ? Colors.black.withValues(alpha: 0.30) : Colors.black.withValues(alpha: 0.04);

    DropdownButton<TaskSort> picker(TaskSort value, ValueChanged<TaskSort> onChanged,
            {TaskSort? exclude}) =>
        DropdownButton<TaskSort>(
          value: value,
          isDense: true,
          underline: const SizedBox(),
          borderRadius: BorderRadius.circular(16),
          dropdownColor: dark ? const Color(0xFF181B20) : Colors.white,
          style: small?.copyWith(
              color: theme.colorScheme.onSurface, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          items: [
            for (final s in TaskSort.values)
              if (s != exclude)
                DropdownMenuItem(
                  value: s,
                  // Subtle Apple Blue tint + bold blue text on the active option.
                 
                  child: Text(
                    s.label,
                    style: s == value
                        ? small?.copyWith(color: const Color(0xFF007AFF), fontWeight: FontWeight.w700)
                        : small,
                  ),
                ),
          ],
          onChanged: (v) => v == null ? null : onChanged(v),
        );

    return SafeArea(
      top: true,
      minimum: const EdgeInsets.only(top: 8),
      child: Padding(
        // Keep the pill clear of any bar above and never clipped at the top.
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Container(
          padding: const EdgeInsets.only(left: 14, right: 4, top: 4, bottom: 4),
          decoration: BoxDecoration(
            color: dark ? AppTheme.cardDark : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(width: 1, color: borderColor),
            boxShadow: [
              BoxShadow(color: shadowColor, blurRadius: 14, offset: const Offset(0, 4)),
            ],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.sort, size: 18, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text('Sort by', style: small?.copyWith(color: AppTheme.muted)),
              const SizedBox(width: 4),
              picker(primary, (p) {
                // Keep the two keys different.
                final s = p == secondary ? primary : secondary;
                state.setSort(p, s);
              }),
              const SizedBox(width: 4),
              Text('then', style: small?.copyWith(color: AppTheme.muted)),
              const SizedBox(width: 4),
              picker(secondary, (s) => state.setSort(primary, s), exclude: primary),
              IconButton(
                tooltip: 'How the priority score works',
                icon: Icon(Icons.info_outline,
                    size: 20, color: theme.colorScheme.onSurfaceVariant),
                onPressed: () => showScoreInfo(context, null, null),
              ),
            ]),
          ),
        ),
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
    final dueColor = overdue || atRisk ? AppTheme.atRiskColor : AppTheme.muted;

    // Clean inline metadata line, all in muted slate; only the ScoreBadge and
    // overlap warnings stay highlighted.
    final details = <String>[
      if (task.hasFixedStart)
        'Starts ${formatDeadline(task.startAt!, now)}'
      else
        formatMinutes(task.plannedMinutes),
      if (task.hasFixedStart) formatMinutes(task.plannedMinutes),
      if (!task.allowSplit && !task.hasFixedStart) 'one block',
      'Importance ${task.importance}/5',
      if (task.postponeCount > 0) 'postponed ${task.postponeCount}×',
    ];
    final meta = [
      'Due ${formatDeadline(task.deadline, now)}',
      ...details,
    ].join(' · ');

    // Inline glyphs at the end of the metadata line: recurrence + reminder.
    final trailingIcons = <IconData>[
      if (task.recurrence.isRecurring) Icons.repeat_rounded,
      if (task.reminderMinutesBefore != null) Icons.notifications_none_rounded,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LiquidGlassCard(
        onTap: () => openTaskEditor(context, task),
        padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: _CompletionRing(
                color: AppTheme.scoreColor(score),
                onTap: () => completeTaskFlow(context, task),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    if (overlaps.isNotEmpty) ...[
                      Icon(Icons.warning_amber_rounded, size: 16, color: AppTheme.overlapColor),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ScoreBadge(task: task, score: score, breakdown: state.scoreBreakdownOf(task)),
                  ]),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${overdue ? 'Overdue · ' : ''}$meta',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: overdue ? AppTheme.atRiskColor : dueColor,
                            letterSpacing: -0.05,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (trailingIcons.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        for (final i in trailingIcons) ...[
                          Icon(i, size: 13, color: AppTheme.muted),
                          const SizedBox(width: 3),
                        ],
                      ],
                    ],
                  ),
                  if (overlaps.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    OverlapWarning(overlaps: overlaps),
                  ],
                  if (atRisk && !overdue) ...[
                    const SizedBox(height: 6),
                    Text(
                      plannedFinish == null
                          ? (task.allowSplit
                              ? "Won't fit in your schedule"
                              : 'No free block of ${formatMinutes(task.plannedMinutes)} · allow splitting?')
                          : 'Will finish ${formatDeadline(plannedFinish!, now)} — after deadline',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppTheme.atRiskColor, letterSpacing: -0.05),
                    ),
                  ],
                ],
              ),
            ),
            _TaskMenu(task: task),
          ],
        ),
      ),
    );
  }
}

/// iOS-style hollow completion ring: a clean 24px circle with a 2px
/// priority-colored border and no glyph, so pending tasks don't look done.
/// While pressed, a faint check fades in as a tap affordance.
class _CompletionRing extends StatefulWidget {
  final Color color;
  final VoidCallback onTap;

  const _CompletionRing({required this.color, required this.onTap});

  @override
  State<_CompletionRing> createState() => _CompletionRingState();
}

class _CompletionRingState extends State<_CompletionRing> {
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Mark done',
      child: SizedBox(
      width: 24,
      height: 24,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(100),
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onTap();
          },
          onHighlightChanged: (v) => setState(() => _held = v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(width: 2, color: widget.color),
              color: _held ? widget.color.withValues(alpha: 0.10) : Colors.transparent,
            ),
            child: Center(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 120),
                opacity: _held ? 0.65 : 0,
                child: Icon(Icons.check_rounded, size: 14, color: widget.color),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Crisp high-contrast pastel alert card: flat pastel fill, darker text of the
/// same hue, 1px pastel border and a soft diffused shadow.
class _PastelAlertCard extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final Color fill;
  final Color textColor;
  final Color borderColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final IconData? trailing;
  final VoidCallback? onTap;

  const _PastelAlertCard({
    required this.margin,
    required this.fill,
    required this.textColor,
    required this.borderColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(width: 1, color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.only(left: 14, top: 12, bottom: 12, right: 10),
            child: Row(children: [
              Icon(icon, size: 22, color: textColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: textColor.withValues(alpha: 0.80),
                            letterSpacing: -0.05,
                          ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Icon(trailing, size: 20, color: textColor),
              ],
            ]),
          ),
        ),
      ),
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
      icon: Icon(Icons.more_vert,
          size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 0),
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