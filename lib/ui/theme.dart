import 'package:material_ui/material_ui.dart';

import '../models/priority.dart';

/// All colours and the app theme live here. Restyle the app from this file.
class AppTheme {
  static const seed = Color(0xFF3F51B5);

  static ThemeData light() => ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
      );

  static ThemeData dark() => ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        useMaterial3: true,
      );

  static Color priorityColor(Priority p) => switch (p) {
        Priority.high => const Color(0xFFD32F2F),
        Priority.medium => const Color(0xFFF57C00),
        Priority.low => const Color(0xFF388E3C),
      };

  static const atRiskColor = Color(0xFFD32F2F);
  static const routineColor = Color(0xFF78909C);
  static const onTimeColor = Color(0xFF43A047);
  static const lateColor = Color(0xFFE53935);
}
