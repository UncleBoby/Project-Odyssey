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
              padding: const EdgeInsets.only(top: 8, bottom: 88),
              itemCount: routines.length + (clashing > 0 ? 1 : 0),
              itemBuilder: (context, i) {
                if (clashing > 0 && i == 0) {
                  return Card(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    color: AppTheme.overlapColor.withValues(alpha: 0.12),
                    child: ListTile(
                      leading: const Icon(Icons.warning_amber_rounded, color: AppTheme.overlapColor),
                      title: Text('$clashing routine${clashing == 1 ? '' : 's'} overlap'),
                      subtitle: const Text('Change a start time, length or day to fix it'),
                    ),
                  );
                }
                final r = routines[i - (clashing > 0 ? 1 : 0)];
                final clashes = overlaps[r.id] ?? const <RoutineOverlap>[];
                return ListTile(
                  leading: Text(formatMinuteOfDay(r.startMinute)),
                  title: Row(children: [
                    if (clashes.isNotEmpty) ...[
                      const Icon(Icons.warning_amber_rounded, size: 18, color: AppTheme.overlapColor),
                      const SizedBox(width: 4),
                    ],
                    Expanded(child: Text(r.name)),
                  ]),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${formatMinutes(r.durationMinutes)} · ${formatWeekdays(r.weekdays)}'
                        '${r.allowTaskOverlap ? ' · can overlap tasks' : ''}'),
                    if (clashes.isNotEmpty) RoutineOverlapWarning(overlaps: clashes),
                  ]),
                  onTap: () => _edit(context, r),
                  trailing: IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => state.deleteRoutine(r.id),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Routine'),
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
