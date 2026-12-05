import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/repository.dart';
import 'services/notification_service.dart';
import 'state/app_state.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(repository: SharedPrefsRepository(), notifier: LocalNotifier());
  // Load saved data, then ask for notification permission (Android 13+).
  state.load().then((_) => state.requestNotificationPermission());
  runApp(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
}

class SchedulerApp extends StatelessWidget {
  const SchedulerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Scheduler',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeShell(),
      );
}
