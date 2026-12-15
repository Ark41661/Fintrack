import 'package:flutter/material.dart';

class AppTheme {
  // Background & Canvas - slate-50 / white
  static const bgSlate = Color(0xFFF8FAFC);
  static const cardWhite = Color(0xFFFFFFFF);
  static const borderSlate = Color(0xFFE2E8F0);
  static const textSlate900 = Color(0xFF0F172A);
  static const textSlate500 = Color(0xFF64748B);
  static const textSlate600 = Color(0xFF475569);

  // Primary - Royal Blue
  static const royalBlue = Color(0xFF2563EB);
  static const royalBlueDark = Color(0xFF1D4ED8);
  static const royalBlueSoftBg = Color(0xFFEFF6FF);
  static const royalBlueSoftText = Color(0xFF1D4ED8);
  static const royalBlueSoftBorder = Color(0xFFBFDBFE);

  // Semantic
  static const emerald = Color(0xFF10B981);
  static const emeraldBg = Color(0xFFECFDF5);
  static const emeraldText = Color(0xFF047857);
  static const rose = Color(0xFFE11D48);
  static const roseBg = Color(0xFFFFF1F2);
  static const roseText = Color(0xFFBE123C);
  static const amber = Color(0xFFF59E0B);
  static const amberBg = Color(0xFFFFFBEB);
  static const amberText = Color(0xFFB45309);
  static const sky = Color(0xFF0EA5E9);
  static const skyBg = Color(0xFFF0F9FF);

  // Legacy aliases for compatibility
  static const primaryGreen = emerald;
  static const warningOrange = amber;
  static const dangerRed = rose;
  static const infoBlue = royalBlue;

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'system-ui', // Placeholder, using default system font
      scaffoldBackgroundColor: bgSlate,
      colorScheme: ColorScheme.fromSeed(
        seedColor: royalBlue,
        primary: royalBlue,
        secondary: royalBlueDark,
        surface: cardWhite,
        error: rose,
        background: bgSlate,
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: bgSlate,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: textSlate900,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: textSlate900, size: 20),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardWhite,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24), // Closer to rounded-3xl
          side: const BorderSide(color: borderSlate, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: borderSlate)
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: borderSlate)
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: royalBlue, width: 2)
        ),
        filled: true,
        fillColor: cardWhite,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardWhite,
        elevation: 0,
        height: 65,
        indicatorColor: Colors.transparent, // We'll handle selection manually or via custom styling
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: royalBlue, fontWeight: FontWeight.w800, fontSize: 10);
          }
          return const TextStyle(color: textSlate500, fontWeight: FontWeight.w700, fontSize: 10);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: royalBlue, size: 22);
          }
          return const IconThemeData(color: textSlate500, size: 22);
        }),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: textSlate900, fontWeight: FontWeight.w900, letterSpacing: -1),
        titleLarge: TextStyle(color: textSlate900, fontWeight: FontWeight.w800, fontSize: 16),
        titleMedium: TextStyle(color: textSlate900, fontWeight: FontWeight.w700, fontSize: 14),
        bodyLarge: TextStyle(color: textSlate900, fontSize: 14),
        bodyMedium: TextStyle(color: textSlate600, fontSize: 13),
        bodySmall: TextStyle(color: textSlate500, fontSize: 11),
        labelLarge: TextStyle(color: textSlate900, fontWeight: FontWeight.w800, fontSize: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: royalBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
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
