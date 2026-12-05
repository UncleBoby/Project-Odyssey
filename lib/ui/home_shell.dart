import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'screens/history_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/routine_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/tasks_screen.dart';
import 'screens/today_screen.dart';

/// Bottom navigation with the five main screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  Timer? _tick;

  static const _titles = ['Tasks', 'Schedule', 'Done', 'Routine', 'Reports'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Refresh once a minute so "due in", "now" and the plan stay current.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) context.read<AppState>().refreshClock();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    super.dispose();
  }

  /// Coming back to the app: update scores, "due in" texts and the plan now,
  /// instead of waiting for the next minute tick.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && mounted) context.read<AppState>().refreshClock();
  }

  @override
  Widget build(BuildContext context) {
    final loaded = context.select<AppState, bool>((s) => s.loaded);
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: !loaded
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: _index, children: const [
              TasksScreen(),
              TodayScreen(),
              HistoryScreen(),
              RoutineScreen(),
              ReportsScreen(),
            ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.checklist), label: 'Tasks'),
          NavigationDestination(icon: Icon(Icons.view_timeline_outlined), label: 'Schedule'),
          NavigationDestination(icon: Icon(Icons.task_alt), label: 'Done'),
          NavigationDestination(icon: Icon(Icons.self_improvement), label: 'Routine'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Reports'),
        ],
      ),
    );
  }
}
