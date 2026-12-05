import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/ids.dart';
import '../../models/routine_block.dart';
import '../../state/app_state.dart';
import '../format.dart';

/// Daily routine: fixed blocks (shower, solat, lunch…) tasks are planned around.
class RoutineScreen extends StatelessWidget {
  const RoutineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final routines = state.routines;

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
              itemCount: routines.length,
              itemBuilder: (context, i) {
                final r = routines[i];
                return ListTile(
                  leading: Text(formatMinuteOfDay(r.startMinute)),
                  title: Text(r.name),
                  subtitle: Text('${formatMinutes(r.durationMinutes)} · ${_daysLabel(r.weekdays)}'),
                  onTap: () => _edit(context, r),
                  trailing: IconButton(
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

  static String _daysLabel(Set<int> days) {
    if (days.length == 7) return 'Every day';
    if (days.length == 5 && days.containsAll({1, 2, 3, 4, 5})) return 'Weekdays';
    if (days.length == 2 && days.containsAll({6, 7})) return 'Weekends';
    final sorted = days.toList()..sort();
    return sorted.map((d) => weekdayShort[d - 1]).join(', ');
  }

  Future<void> _edit(BuildContext context, RoutineBlock? r) async {
    final result = await showDialog<RoutineBlock>(
      context: context,
      builder: (_) => _RoutineDialog(routine: r),
    );
    if (result != null && context.mounted) await context.read<AppState>().saveRoutine(result);
  }
}

class _RoutineDialog extends StatefulWidget {
  final RoutineBlock? routine;
  const _RoutineDialog({this.routine});

  @override
  State<_RoutineDialog> createState() => _RoutineDialogState();
}

class _RoutineDialogState extends State<_RoutineDialog> {
  late final _name = TextEditingController(text: widget.routine?.name ?? '');
  late int _start = widget.routine?.startMinute ?? 7 * 60;
  late int _duration = widget.routine?.durationMinutes ?? 30;
  late final Set<int> _days = {...(widget.routine?.weekdays ?? const {1, 2, 3, 4, 5, 6, 7})};

  static const _presets = ['Shower', 'Solat', 'Breakfast', 'Lunch', 'Dinner', 'Class', 'Gym', 'Commute'];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final durations = {5, 10, 15, 20, 30, 45, 60, 90, 120, 180, _duration}.toList()..sort();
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
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _name.text.trim().isEmpty || _days.isEmpty
              ? null
              : () => Navigator.pop(
                    context,
                    RoutineBlock(
                      id: widget.routine?.id ?? newId(),
                      name: _name.text.trim(),
                      startMinute: _start,
                      durationMinutes: _duration,
                      weekdays: _days,
                    ),
                  ),
          child: const Text('Save'),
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
