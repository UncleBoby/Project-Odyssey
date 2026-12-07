import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'screens/history_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/routine_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/tasks_screen.dart';
import 'screens/today_screen.dart';
import 'theme.dart';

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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      // Let content scroll underneath the floating dock so the frosted
      // backdrop blur has something to blur.
      extendBody: true,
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
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Barely-there cool wash so the frosted glass has a hint of depth
          // without competing with the crisp white cards.
          const _AmbientWash(),
          if (!loaded)
            const Center(child: CircularProgressIndicator())
          else
            // Directional iOS tab switch: the content slides in from the
            // right (forward) or left (back) with a fade — without recreating
            // the IndexedStack, so each screen keeps its state and scroll
            // position.
            _TabSlideTransition(
              index: _index,
              child: Theme(
                // Each tab is its own Scaffold; make their backgrounds
                // transparent so the wash shows through the frosted surfaces.
                data: Theme.of(context).copyWith(scaffoldBackgroundColor: Colors.transparent),
                child: IndexedStack(index: _index, children: const [
                  TasksScreen(),
                  TodayScreen(),
                  HistoryScreen(),
                  RoutineScreen(),
                  ReportsScreen(),
                ]),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + bottomInset,
            child: _GlassDock(
              selectedIndex: _index,
              onSelect: (i) {
                HapticFeedback.selectionClick();
                setState(() => _index = i);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Subtle vertical cool gradient on the plain background — enough depth for
/// the frosted blur to register, still bright and clean.
class _AmbientWash extends StatelessWidget {
  const _AmbientWash();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? [
                  const Color(0xFF14171D),
                  AppTheme.obsidian,
                ]
              : [
                  Colors.white,
                  AppTheme.frost,
                  const Color(0xFFEDF0F4),
                ],
        ),
      ),
    );
  }
}

/// True iOS frosted-glass floating dock capsule: 28px radius, backdrop blur,
/// bright translucent fill, a crisp specular rim, a soft diffused shadow, and
/// a single Apple-Blue tinted pill that glides left-to-right behind whichever
/// icon is active. Icons only — no labels, so nothing can overflow.
class _GlassDock extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _GlassDock({required this.selectedIndex, required this.onSelect});

  static const _items = <(IconData, IconData, String)>[
    (Icons.checklist, Icons.checklist, 'Tasks'),
    (Icons.view_timeline_outlined, Icons.view_timeline, 'Schedule'),
    (Icons.task_alt, Icons.task_alt, 'Done'),
    (Icons.self_improvement, Icons.self_improvement, 'Routine'),
    (Icons.bar_chart, Icons.bar_chart, 'Reports'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(28);
    // Light: bright translucent white with a specular rim. Dark: deep charcoal
    // glass with a faint light edge.
    // glass with a faint light edge.
    final fillColor = dark
        ? const Color(0xFF181B20).withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.72);
    final borderColor = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.90);
    final shadowColor = dark
        ? Colors.black.withValues(alpha: 0.30)
        : Colors.black.withValues(alpha: 0.06);

    // Shadow sits outside the clip so it isn't cut off by ClipRRect.
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(color: shadowColor, blurRadius: 20, offset: const Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: radius,
              border: Border.all(width: 1.2, color: borderColor),
            ),
            child: LayoutBuilder(builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / _items.length;
              // The pill is a true circle: capped by both the slot width and
              // the icon row height, so it stays round however the dock
              // stretches.
              final rowHeight = constraints.hasBoundedHeight ? constraints.maxHeight : 39.0; // 23px icon + 8px padding top/bottom
              final pillSize = math.min(slotWidth, math.min(rowHeight, 44.0));
              return Stack(children: [
                // Single sliding indicator: glides left-to-right across the
                // five icons whenever the active tab changes.
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  left: selectedIndex * slotWidth + (slotWidth - pillSize) / 2,
                  width: pillSize,
                  top: (rowHeight - pillSize) / 2,
                  height: pillSize,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.primary.withValues(alpha: 0.14),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      _DockIcon(
                        icon: _items[i].$1,
                        activeIcon: _items[i].$2,
                        label: _items[i].$3,
                        selected: i == selectedIndex,
                        onTap: () => onSelect(i),
                      ),
                  ],
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

/// One icon-only dock tab with a Tooltip for accessibility. The Apple-Blue
/// tinted highlight behind the active icon is drawn once by the dock's
/// sliding pill, so the tab itself is just the icon and its ink ripple.
class _DockIcon extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DockIcon({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;

    return Expanded(
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(100),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: Icon(selected ? activeIcon : icon, size: 23, color: fg,
                        key: ValueKey(selected ? activeIcon : icon)),
                  ),
                ),
              ),
            ),
        ),
      ),
    );
  }
}

/// Replays a directional horizontal slide + fade whenever the tab index
/// changes — content enters from the right when moving forward and from the
/// left when moving back — while keeping the child subtree alive (the
/// IndexedStack preserves each screen's state and scroll position).
class _TabSlideTransition extends StatefulWidget {
  final int index;
  final Widget child;

  const _TabSlideTransition({required this.index, required this.child});

  @override
  State<_TabSlideTransition> createState() => _TabSlideTransitionState();
}

class _TabSlideTransitionState extends State<_TabSlideTransition>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    _controller.value = 1; // Skip the animation on first appearance.
  }

  @override
  void didUpdateWidget(_TabSlideTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(0.06 * _direction, 0),
          end: Offset.zero,
        ).animate(_curve),
        child: widget.child,
      ),
    );
  }
}