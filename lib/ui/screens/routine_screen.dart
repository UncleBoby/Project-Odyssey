
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/ids.dart';
import '../../logic/overlaps.dart';
import '../../models/routine_block.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/badges.dart';

/// Daily routine: fixed blocks (shower, solat, lunch…) tasks are planned around.
class RoutineScreen extends StatelessWidget {
  const RoutineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final routines = state.routines;
    final overlaps = state.routineOverlaps;
    final clashing = overlaps.length;

    return Scaffold(
      body: routines.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Add the fixed parts of your day — shower, solat, meals, class — '
                  'and tasks will be scheduled around them.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              // Keep the last cards scrolling clear of the frosted glass dock.
              padding: const EdgeInsets.only(top: 8, bottom: 130),
              itemCount: routines.length + (clashing > 0 ? 1 : 0),
              itemBuilder: (context, i) {
                if (clashing > 0 && i == 0) {
                  return _PastelAlertCard(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    fill: AppTheme.warningFill,
                    textColor: AppTheme.warningText,
                    borderColor: AppTheme.warningBorder,
                    icon: Icons.warning_amber_rounded,
                    title: '$clashing routine${clashing == 1 ? '' : 's'} overlap',
                    subtitle: 'Change a start time, length or day to fix it',
                  );
                }
                final r = routines[i - (clashing > 0 ? 1 : 0)];
                final clashes = overlaps[r.id] ?? const <RoutineOverlap>[];
                return _RoutineCard(
                  routine: r,
                  clashes: clashes,
                  onTap: () => _edit(context, r),
                  onDelete: () => state.deleteRoutine(r.id),
                );
              },
            ),
      floatingActionButton: Padding(
        // Float the blue pill above the dock, clear of the scrolling cards.
        padding: const EdgeInsets.only(bottom: 68),
        child: _BlueFabPill(onPressed: () => _edit(context, null)),
      ),
    );
  }

  Future<void> _edit(BuildContext context, RoutineBlock? r) async {
    final others = context.read<AppState>().routines.where((x) => x.id != r?.id).toList();
    final result = await showDialog<RoutineBlock>(
      context: context,
      builder: (_) => _RoutineDialog(routine: r, others: others),
    );
    if (result != null && context.mounted) await context.read<AppState>().saveRoutine(result);
  }
}

/// One daily routine: a clean white LiquidGlassCard with the start time pill on
/// the left, bold title, duration + weekday metadata in muted slate, a crisp
/// clash chip and a subtle delete icon.
class _RoutineCard extends StatelessWidget {
  final RoutineBlock routine;
  final List<RoutineOverlap> clashes;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _RoutineCard({
    required this.routine,
    required this.clashes,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = [
      formatMinutes(routine.durationMinutes),
      formatWeekdays(routine.weekdays),
      if (routine.allowTaskOverlap) 'can overlap tasks',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: LiquidGlassCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: _TimePill(text: formatMinuteOfDay(routine.startMinute)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (clashes.isNotEmpty) ...[
                  const Icon(Icons.warning_amber_rounded, size: 16, color: AppTheme.overlapColor),
                  const SizedBox(width: 5),
                ],
                Expanded(
                  child: Text(routine.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                ),
              ]),
              const SizedBox(height: 4),
              Text(meta,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05)),
              if (clashes.isNotEmpty) ...[
                const SizedBox(height: 6),
                RoutineOverlapWarning(overlaps: clashes),
              ],
            ]),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline, size: 20),
            color: theme.colorScheme.onSurfaceVariant,
            visualDensity: VisualDensity.compact,
            onPressed: onDelete,
          ),
        ]),
      ),
    );
  }
}

/// Crisp start-time capsule: soft neutral fill, bold tabular figures.
class _TimePill extends StatelessWidget {
  final String text;
  const _TimePill({required this.text});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: dark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: dark ? Colors.white.withValues(alpha: 0.85) : const Color(0xFF374151),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Crisp Apple Blue "+ Routine" pill floating above the dock.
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
        onTap: onPressed,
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
                'Routine',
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

class _RoutineDialog extends StatefulWidget {
  final RoutineBlock? routine;

  /// The other routines, to warn about overlaps while editing.
  final List<RoutineBlock> others;
  const _RoutineDialog({this.routine, this.others = const []});

  @override
  State<_RoutineDialog> createState() => _RoutineDialogState();
}

class _RoutineDialogState extends State<_RoutineDialog> {
  late final _name = TextEditingController(text: widget.routine?.name ?? '');
  late final String _id = widget.routine?.id ?? newId();
  late int _start = widget.routine?.startMinute ?? 7 * 60;
  late int _duration = widget.routine?.durationMinutes ?? 30;
  late final Set<int> _days = {...(widget.routine?.weekdays ?? const {1, 2, 3, 4, 5, 6, 7})};
  late bool _allowTaskOverlap = widget.routine?.allowTaskOverlap ?? false;

  static const _presets = ['Shower', 'Solat', 'Breakfast', 'Lunch', 'Dinner', 'Class', 'Gym', 'Commute'];

  RoutineBlock get _draft => RoutineBlock(
        id: _id,
        name: _name.text.trim().isEmpty ? 'This routine' : _name.text.trim(),
        startMinute: _start,
        durationMinutes: _duration,
        weekdays: {..._days},
        allowTaskOverlap: _allowTaskOverlap,
      );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final durations = {5, 10, 15, 20, 30, 45, 60, 90, 120, 180, _duration}.toList()..sort();
    final clashes = _days.isEmpty
        ? const <RoutineOverlap>[]
        : findRoutineOverlaps([...widget.others, _draft])[_id] ?? const <RoutineOverlap>[];
    return AlertDialog(
      title: Text(widget.routine == null ? 'New routine' : 'Edit routine'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: -8, children: [
            for (final p in _presets)
              ActionChip(label: Text(p), onPressed: () => setState(() => _name.text = p)),
          ]),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Starts at'),
            trailing: Text(formatMinuteOfDay(_start)),
            onTap: () async {
              final t = await showTimePicker(context: context, initialTime: minuteToTimeOfDay(_start));
              if (t != null) setState(() => _start = timeOfDayToMinute(t));
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Takes'),
            trailing: DropdownButton<int>(
              value: _duration,
              items: [for (final m in durations) DropdownMenuItem(value: m, child: Text(formatMinutes(m)))],
              onChanged: (v) => setState(() => _duration = v!),
            ),
          ),
          Wrap(spacing: 4, children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(weekdayShort[d - 1]),
                selected: _days.contains(d),
                onSelected: (v) => setState(() => v ? _days.add(d) : _days.remove(d)),
              ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Can overlap with tasks'),
            subtitle: const Text('E.g. a prayer you can do during an outing. Tasks can be planned '
                'over it, with no overlap warning.'),
            value: _allowTaskOverlap,
            onChanged: (v) => setState(() => _allowTaskOverlap = v),
          ),
          if (clashes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('This overlaps another routine. You can still save it.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.overlapColor, fontWeight: FontWeight.bold)),
            RoutineOverlapWarning(overlaps: clashes),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _name.text.trim().isEmpty || _days.isEmpty
              ? null
              : () => Navigator.pop(context, _draft),
          child: Text(clashes.isEmpty ? 'Save' : 'Save anyway'),
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }
}

class _PastelAlertCard extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final Color fill;
  final Color textColor;
  final Color borderColor;
  final IconData icon;
  final String title;
  final String subtitle;

  const _PastelAlertCard({
    required this.margin,
    required this.fill,
    required this.textColor,
    required this.borderColor,
    required this.icon,
    required this.title,
    required this.subtitle,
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
            ]),
          ),
        ),
      ),
    );
  }
}