// Tests for build 3.5: readable inputs in dark mode and action pop-ups
// that slide away on their own after 5 seconds.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:scheduler_app/data/repository.dart';
import 'package:scheduler_app/main.dart';
import 'package:scheduler_app/services/notification_service.dart';
import 'package:scheduler_app/state/app_state.dart';
import 'package:scheduler_app/ui/screens/routine_screen.dart';
import 'package:scheduler_app/ui/screens/task_edit_screen.dart';
import 'package:scheduler_app/ui/theme.dart';

// Friday 5 Dec 2025, 09:00.
final now = DateTime(2025, 12, 5, 9);

Future<AppState> newState() async {
  final s = AppState(repository: InMemoryRepository(), notifier: NoopNotifier(), clock: () => now);
  await s.load();
  return s;
}

/// WCAG contrast ratio between two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// The colour actually painted behind the text of [field]: its fill (from
/// the field or the theme) laid over the card it sits on.
Color fieldBackground(WidgetTester tester, Finder field, Color card) {
  final decorator = tester.widget<InputDecorator>(
      find.descendant(of: field, matching: find.byType(InputDecorator)));
  final theme = Theme.of(tester.element(field));
  final d = decorator.decoration;
  final filled = d.filled ?? theme.inputDecorationTheme.filled;
  final fill = d.fillColor ?? theme.inputDecorationTheme.fillColor;
  if (!filled || fill == null) return card;
  return Color.alphaBlend(fill, card);
}

Color textColor(WidgetTester tester, Finder field) =>
    tester.widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText))).style.color!;

Widget themed(AppState s, Widget home, ThemeMode mode) => ChangeNotifierProvider.value(
    value: s,
    child: MaterialApp(
        theme: AppTheme.light(), darkTheme: AppTheme.dark(), themeMode: mode, home: home));

void main() {
  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    final card = mode == ThemeMode.dark ? AppTheme.cardDark : Colors.white;

    testWidgets('task editor: typed text is readable in ${mode.name} mode', (tester) async {
      final s = await newState();
      await tester.pumpWidget(themed(s, const TaskEditScreen(), mode));
      await tester.pump();
      final notes = find.widgetWithText(TextFormField, 'Notes (optional)');
      for (var i = 0; i < 2; i++) {
        if (i == 1) {
          await tester.scrollUntilVisible(notes, 300,
              scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
        }
        final f = i == 0 ? find.byType(TextFormField).first : notes;
        await tester.enterText(f, 'Typed text');
        await tester.pump();
        final ratio = contrast(textColor(tester, f), fieldBackground(tester, f, card));
        expect(ratio, greaterThanOrEqualTo(4.5),
            reason: 'field $i: text ${textColor(tester, f)} on ${fieldBackground(tester, f, card)}');
      }
    });

    testWidgets('routine editor: typed name is readable in ${mode.name} mode', (tester) async {
      final s = await newState();
      await tester.pumpWidget(themed(s, const RoutineScreen(), mode));
      await tester.pump();
      await tester.tap(find.text('Routine'));
      await tester.pumpAndSettle();
      final f = find.byType(TextField).first;
      await tester.enterText(f, 'Read');
      await tester.pump();
      final dialogBg = mode == ThemeMode.dark ? AppTheme.cardDark : Colors.white;
      final ratio = contrast(textColor(tester, f), fieldBackground(tester, f, dialogBg));
      expect(ratio, greaterThanOrEqualTo(4.5));
    });
  }

  group('toast after dropping a task', () {
    Future<AppState> dropOne(WidgetTester tester) async {
      final s = await newState();
      await s.saveTask(s.newTaskDraft().copyWith(title: 'Old idea', deadline: DateTime(2025, 12, 5, 18)));
      await tester.pumpWidget(ChangeNotifierProvider.value(value: s, child: const SchedulerApp()));
      await tester.pump();
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drop (keep in reports)'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Drop'));
      await tester.pump(); // the toast starts to show
      return s;
    }

    Offset slideOffset(WidgetTester tester) => tester
        .widget<SlideTransition>(find.ancestor(of: find.text('Dropped: Old idea'), matching: find.byType(SlideTransition)).first)
        .position
        .value;

    testWidgets('slides in, then slides away and is gone after 5 seconds', (tester) async {
      final s = await dropOne(tester);
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('Dropped: Old idea'), findsOneWidget);
      expect(slideOffset(tester).dy, greaterThan(0)); // still sliding up
      await tester.pump(const Duration(milliseconds: 600));
      expect(slideOffset(tester), Offset.zero); // fully in
      expect(find.text('Undo'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 4100)); // 4.76s: slide-out starts at 4.72s
      await tester.pump(const Duration(milliseconds: 100)); // 4.86s: sliding out
      expect(slideOffset(tester).dy, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 240)); // 5.1s: slid out
      expect(tester.widget<FadeTransition>(find.ancestor(of: find.text('Dropped: Old idea'), matching: find.byType(FadeTransition)).first).opacity.value, 0);
      // The SnackBar frame's own 5s timer starts after its entry animation,
      // so the (already invisible) frame is removed a moment later.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Dropped: Old idea'), findsNothing);
      expect(s.pendingTasks(), isEmpty); // still dropped
    });

    testWidgets('Undo within 5 seconds restores the task and closes the toast', (tester) async {
      final s = await dropOne(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.pendingTasks().single.title, 'Old idea');
      expect(find.text('Dropped: Old idea'), findsNothing);
    });
  });
}
