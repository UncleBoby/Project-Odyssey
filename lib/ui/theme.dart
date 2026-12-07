import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../logic/priority_score.dart';

/// All colours and the app theme live here. Restyle the app from this file.
class AppTheme {
  /// Apple System Blue accent.
  static const seed = Color(0xFF007AFF);

  /// Clean near-white background of the bright light theme.
  static const frost = Color(0xFFF5F6F8);

  /// Deep charcoal background of the dark theme.
  static const obsidian = Color(0xFF0F1115);

  /// Apple System Blue.
  static const accent = Color(0xFF007AFF);

  /// Crisp 1px card/dock hairline for the light theme.
  static const hairline = Color(0xFFE5E7EB);

  /// Card surface of the dark theme.
  static const cardDark = Color(0xFF181B20);

  /// Muted slate for secondary metadata text.
  static const muted = Color(0xFF6B7280);

  /// Crisp pastel warning (overlap) palette: warm amber.
  static const warningFill = Color(0xFFFFFBEB);
  static const warningText = Color(0xFF92400E);
  static const warningBorder = Color(0xFFFDE68A);

  /// Crisp pastel danger ("stuck tasks") palette: soft rose.
  static const dangerFill = Color(0xFFFEF2F2);
  static const dangerText = Color(0xFF991B1B);
  static const dangerBorder = Color(0xFFFECACA);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light)
        .copyWith(primary: accent);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: frost,
      textTheme: _tighten(base.textTheme),
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: frost.withValues(alpha: 0.94),
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        shape: const Border(),
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white.withValues(alpha: 0.94),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      // iOS-popover-style menus: crisp white surface, 16px corners, 1px
      // hairline, a soft diffused shadow and an Apple-Blue selection tint.
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(width: 1, color: AppTheme.hairline),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(Colors.white),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(4),
          shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: 0.10)),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
          ),
          side: const WidgetStatePropertyAll(BorderSide(width: 1, color: AppTheme.hairline)),
        ),
      ),
      // Translucent frosted floating toast: 22px corners, dark-on-light text
      // and Apple-Blue action labels. Callers pass the 5s duration and the
      // bottom margin that lifts it above the dock.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.white.withValues(alpha: 0.90),
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(width: 1, color: AppTheme.hairline),
        ),
        contentTextStyle: const TextStyle(
          color: Color(0xFF111827),
          fontSize: 14,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.2,
        ),
        actionTextColor: accent,
      ),
      // Soft grey fill behind filled text fields; typed text uses onSurface.
      inputDecorationTheme: const InputDecorationTheme(fillColor: Color(0xFFF3F4F6)),
      dividerTheme: DividerThemeData(
        color: scheme.onSurface.withValues(alpha: 0.08),
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark)
        .copyWith(primary: accent);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: obsidian,
      textTheme: _tighten(base.textTheme),
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: obsidian.withValues(alpha: 0.94),
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        shape: const Border(),
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardDark,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      // Same iOS popover look on the dark charcoal surface, with a faint
      // light hairline instead of the light theme's grey one.
      popupMenuTheme: PopupMenuThemeData(
        color: cardDark,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.30),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(width: 1, color: Colors.white.withValues(alpha: 0.10)),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(cardDark),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(4),
          shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: 0.30)),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(width: 1, color: Colors.white.withValues(alpha: 0.10)),
          ),
        ),
      ),
      // Dark frosted toast: near-black glass with white text and an
      // Apple-Blue action label.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1C1F26).withValues(alpha: 0.90),
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.2,
        ),
        actionTextColor: accent,
      ),
      // Faint light tint behind filled text fields, so the light typed
      // text stays readable on the dark card.
      inputDecorationTheme: InputDecorationTheme(fillColor: Colors.white.withValues(alpha: 0.08)),
      dividerTheme: DividerThemeData(
        color: Colors.white.withValues(alpha: 0.10),
        thickness: 1,
        space: 1,
      ),
    );
  }

  /// iOS-style tight letter-spacing across the type ramp.
  static TextTheme _tighten(TextTheme t) => t.copyWith(
        displayLarge: _tight(t.displayLarge, -1.2),
        displayMedium: _tight(t.displayMedium, -1.0),
        displaySmall: _tight(t.displaySmall, -0.8),
        headlineLarge: _tight(t.headlineLarge, -0.8),
        headlineMedium: _tight(t.headlineMedium, -0.6),
        headlineSmall: _tight(t.headlineSmall, -0.4),
        titleLarge: _tight(t.titleLarge, -0.4),
        titleMedium: _tight(t.titleMedium, -0.3),
        titleSmall: _tight(t.titleSmall, -0.2),
        bodyLarge: _tight(t.bodyLarge, -0.2),
        bodyMedium: _tight(t.bodyMedium, -0.1),
        bodySmall: _tight(t.bodySmall, -0.05),
        labelLarge: _tight(t.labelLarge, -0.2),
      );

  static TextStyle? _tight(TextStyle? style, double spacing) =>
      style?.copyWith(letterSpacing: spacing);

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

  /// Crisp pastel overlap-warning pill palette: soft orange fill, burnt text.
  static const overlapFill = Color(0xFFFFF7ED);
  static const overlapText = Color(0xFFC2410C);
  static const overlapBorder = Color(0xFFFED7AA);

  static const routineColor = Color(0xFF78909C);
  static const onTimeColor = Color(0xFF43A047);
  static const lateColor = Color(0xFFE53935);
}

/// Crisp white "Liquid Glass" surface for all screens: frosted backdrop blur,
/// solid white fill with a 1px `#E5E7EB` hairline and one very light diffused
/// shadow — clean and high-contrast like an iOS productivity app.
class LiquidGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius borderRadius;

  /// Optional tint blended into the white fill (e.g. a score band colour).
  final Color? tint;

  /// Fully custom fill; overrides [tint] and the default crisp white look.
  final Gradient? fill;
  final VoidCallback? onTap;

  const LiquidGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.tint,
    this.fill,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? AppTheme.cardDark : Colors.white.withValues(alpha: 0.94);
    final borderColor = dark ? Colors.white.withValues(alpha: 0.10) : AppTheme.hairline;
    final shadowColor = dark ? Colors.black.withValues(alpha: 0.30) : Colors.black.withValues(alpha: 0.04);
    final tinted = tint == null
        ? null
        : Color.alphaBlend(tint!.withValues(alpha: dark ? 0.22 : 0.10), base);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(color: shadowColor, blurRadius: 14, offset: const Offset(0, 4)),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              gradient: fill,
              color: fill == null ? (tinted ?? base) : null,
              borderRadius: borderRadius,
              border: Border.all(width: 1, color: borderColor),
            ),
            child: onTap == null
                ? child
                : Material(
                    type: MaterialType.transparency,
                    child: InkWell(onTap: onTap, child: child),
                  ),
          ),
        ),
      ),
    );
  }
}