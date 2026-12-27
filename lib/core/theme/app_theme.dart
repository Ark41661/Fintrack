import 'package:flutter/material.dart';

/// FinTrack "Obsidian Wealth" Design System
/// Inspired by Mercury, Revolut Ultra, & Apple Card — tonal surfaces, zero border noise,
/// Plus Jakarta Sans typography with tabular figures for financial precision.
class AppTheme {
  static const fontFamily = 'PlusJakartaSans';

  // Light Mode Tonal Surfaces (Warm Alabaster + Pure White)
  static const bgSlate = Color(0xFFF4F5F7);
  static const cardWhite = Color(0xFFFFFFFF);
  static const surfaceSubtle = Color(0xFFECEFF3);
  static const borderSlate = Color(0xFFE5E7EB);
  static const textSlate900 = Color(0xFF0B1120);
  static const textSlate600 = Color(0xFF475569);
  static const textSlate500 = Color(0xFF64748B);

  // Dark Mode Tonal Surfaces (True Charcoal + Elevated Slate)
  static const darkBg = Color(0xFF0A0D12);
  static const darkCard = Color(0xFF141923);
  static const darkSurfaceSubtle = Color(0xFF1D2433);
  static const darkBorder = Color(0xFF232C3D);
  static const darkTextPrimary = Color(0xFFF8FAFC);
  static const darkTextSecondary = Color(0xFF94A3B8);

  // Brand Core — Deep Obsidian + Emerald Wealth + Warm Gold
  static const obsidian = Color(0xFF0F172A);
  static const obsidianSoft = Color(0xFF1E293B);
  static const royalBlue = Color(0xFF0F172A); // Brand primary alias -> Deep Obsidian
  static const royalBlueDark = Color(0xFF020617);
  static const royalBlueSoftBg = Color(0xFFF1F5F9);
  static const royalBlueSoftText = Color(0xFF0F172A);
  static const royalBlueSoftBorder = Color(0xFFCBD5E1);

  // Semantic Accents (Refined, Low-Anxiety Institutional Palette)
  static const emerald = Color(0xFF059669);
  static const emeraldBright = Color(0xFF34D399);
  static const emeraldBg = Color(0xFFECFDF5);
  static const emeraldText = Color(0xFF047857);

  static const rose = Color(0xFFE11D48);
  static const roseBg = Color(0xFFFFF1F2);
  static const roseText = Color(0xFFBE123C);

  static const amber = Color(0xFFD97706);
  static const amberBright = Color(0xFFFBBF24);
  static const amberBg = Color(0xFFFFFBEB);
  static const amberText = Color(0xFFB45309);

  static const sky = Color(0xFF0284C7);
  static const skyBg = Color(0xFFF0F9FF);

  // Legacy aliases for compatibility
  static const primaryGreen = emerald;
  static const warningOrange = amber;
  static const dangerRed = rose;
  static const infoBlue = sky;

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color scaffoldBg(BuildContext context) =>
      isDark(context) ? darkBg : bgSlate;

  static Color surfaceCard(BuildContext context) =>
      isDark(context) ? darkCard : cardWhite;

  static Color subtleFill(BuildContext context) =>
      isDark(context) ? darkSurfaceSubtle : surfaceSubtle;

  static Color borderColor(BuildContext context) =>
      isDark(context) ? darkBorder : borderSlate;

  static Color hairline(BuildContext context) => isDark(context)
      ? Colors.white.withValues(alpha: 0.07)
      : Colors.black.withValues(alpha: 0.06);

  static Color primaryText(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textSlate900;

  static Color secondaryText(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSlate500;

  static Color accentPrimary(BuildContext context) =>
      isDark(context) ? emeraldBright : obsidian;

  static Color accentOnPrimary(BuildContext context) =>
      isDark(context) ? const Color(0xFF052E16) : Colors.white;

  static TextStyle moneyStyle(
    BuildContext context, {
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? primaryText(context),
      letterSpacing: letterSpacing ?? (fontSize >= 24 ? -0.8 : -0.2),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static List<BoxShadow> softShadow(BuildContext context) {
    if (isDark(context)) return const [];
    return [
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.04),
        blurRadius: 20,
        offset: const Offset(0, 6),
      ),
    ];
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: bgSlate,
      colorScheme: ColorScheme.fromSeed(
        seedColor: obsidian,
        brightness: Brightness.light,
        primary: obsidian,
        onPrimary: Colors.white,
        secondary: emerald,
        onSecondary: Colors.white,
        surface: cardWhite,
        error: rose,
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: bgSlate,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: textSlate900,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: textSlate900, size: 22),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardWhite,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.black.withValues(alpha: 0.06),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: obsidian, width: 1.5),
        ),
        filled: true,
        fillColor: surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: const TextStyle(color: textSlate500, fontSize: 13),
        labelStyle: const TextStyle(color: textSlate600, fontSize: 13, fontWeight: FontWeight.w500),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontFamily: fontFamily,
          color: textSlate900,
          fontWeight: FontWeight.w800,
          fontSize: 30,
          letterSpacing: -1.0,
        ),
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          color: textSlate900,
          fontWeight: FontWeight.w800,
          fontSize: 24,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          color: textSlate900,
          fontWeight: FontWeight.w700,
          fontSize: 18,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          color: textSlate900,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
        bodyLarge: TextStyle(fontFamily: fontFamily, color: textSlate900, fontSize: 14),
        bodyMedium: TextStyle(fontFamily: fontFamily, color: textSlate600, fontSize: 13),
        bodySmall: TextStyle(fontFamily: fontFamily, color: textSlate500, fontSize: 12),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          color: textSlate900,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: obsidian,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textSlate900,
          side: BorderSide(color: Colors.black.withValues(alpha: 0.12)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: obsidian,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: darkBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: emerald,
        brightness: Brightness.dark,
        primary: emeraldBright,
        onPrimary: const Color(0xFF052E16),
        secondary: emerald,
        surface: darkCard,
        error: rose,
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: darkBg,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: darkTextPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: darkTextPrimary, size: 22),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: darkCard,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.white.withValues(alpha: 0.07),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: emeraldBright, width: 1.5),
        ),
        filled: true,
        fillColor: darkSurfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: const TextStyle(color: darkTextSecondary, fontSize: 13),
        labelStyle: const TextStyle(color: darkTextSecondary, fontSize: 13, fontWeight: FontWeight.w500),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontFamily: fontFamily,
          color: darkTextPrimary,
          fontWeight: FontWeight.w800,
          fontSize: 30,
          letterSpacing: -1.0,
        ),
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          color: darkTextPrimary,
          fontWeight: FontWeight.w800,
          fontSize: 24,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          color: darkTextPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 18,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          color: darkTextPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
        bodyLarge: TextStyle(fontFamily: fontFamily, color: darkTextPrimary, fontSize: 14),
        bodyMedium: TextStyle(fontFamily: fontFamily, color: darkTextSecondary, fontSize: 13),
        bodySmall: TextStyle(fontFamily: fontFamily, color: darkTextSecondary, fontSize: 12),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          color: darkTextPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: emeraldBright,
          foregroundColor: const Color(0xFF052E16),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: darkTextPrimary,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: darkSurfaceSubtle,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: darkTextPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  static Color freeCashColor(double freeCash, double totalBalance) {
    if (freeCash < 0) return rose;
    if (totalBalance > 0 && freeCash < totalBalance * 0.15) return amber;
    return emerald;
  }

  static Color budgetColor(double percentage) {
    if (percentage >= 1.0) return rose;
    if (percentage >= 0.75) return amber;
    return emerald;
  }
}
