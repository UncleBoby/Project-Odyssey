import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:scheduler_app/data/repository.dart';
import 'package:scheduler_app/main.dart';
import 'package:scheduler_app/services/notification_service.dart';
import 'package:scheduler_app/state/app_state.dart';

void main() {
  testWidgets('app starts, shows demo tasks and all tabs open', (tester) async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier());
    await state.load();
    await state.loadDemoData();

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();

    expect(find.text('Hackathon: finish app demo'), findsOneWidget);

    for (final tab in ['Schedule', 'Routine', 'Reports', 'Tasks']) {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  });
}
