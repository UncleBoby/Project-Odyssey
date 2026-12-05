import 'package:material_ui/material_ui.dart';

import '../logic/priority_score.dart';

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

  /// Colour for a priority score band (0-24 low ... 75-100 critical).
  static Color scoreColor(int score) => switch (scoreBand(score)) {
        ScoreBand.critical => const Color(0xFFD32F2F),
        ScoreBand.high => const Color(0xFFF57C00),
        ScoreBand.medium => const Color(0xFF1976D2),
        ScoreBand.low => const Color(0xFF388E3C),
      };

  /// Colour for the user's 1-5 importance rating.
  static Color importanceColor(int importance) => switch (importance) {
        >= 5 => const Color(0xFFD32F2F),
        4 => const Color(0xFFF57C00),
        3 => const Color(0xFF1976D2),
        _ => const Color(0xFF388E3C),
      };

  static const atRiskColor = Color(0xFFD32F2F);
  static const overlapColor = Color(0xFFE65100);
  static const routineColor = Color(0xFF78909C);
  static const onTimeColor = Color(0xFF43A047);
  static const lateColor = Color(0xFFE53935);
}
