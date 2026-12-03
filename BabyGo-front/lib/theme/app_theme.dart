import 'package:flutter/material.dart';

/// 全应用共享的设计 token。
/// 组件里尽量引用这里的值，避免散落硬编码色值。
class AppTokens {
  static const Color primary = Color(0xFF5B6CFF);
  static const Color primaryDark = Color(0xFF3F4FD6);
  static const Color accent = Color(0xFFFF8A3D);
  static const Color softBg = Color(0xFFF7F8FC);
  static const Color kidBg = Color(0xFFFFF9E7);
  static const Color kidPrimary = Color(0xFFF5A623);
  static const Color kidPrimaryLight = Color(0xFFF7B74E);
  static const Color kidPrimaryDark = Color(0xFFE65100);
  static const Color kidPink = Color(0xFFF5576C);
  static const Color kidBlue = Color(0xFF4FACFE);
  static const Color kidGreen = Color(0xFF43E97B);
  static const Color skyTop = Color(0xFF6C7BFF);
  static const Color skyBottom = Color(0xFFB98CFF);
  static const Color kidSkyTop = Color(0xFFFFB36B);
  static const Color kidSkyBottom = Color(0xFFFF7BA2);
  static const Color star = Color(0xFFFFC107);
  static const Color success = Color(0xFF2BB673);
  static const Color danger = Color(0xFFE45757);
  static const Color textPrimary = Color(0xFF2C2C2A);
  static const Color textSecondary = Color(0xFF5F5E5A);

  static const double radiusSm = 10.0;
  static const double radiusMd = 14.0;
  static const double radiusLg = 20.0;
  static const double spaceSm = 8.0;
  static const double spaceMd = 16.0;
  static const double spaceLg = 24.0;

  static const Duration durationFast = Duration(milliseconds: 200);
  static const Duration durationNormal = Duration(milliseconds: 400);
}

class AppTheme {
  static const Color primary = AppTokens.primary;
  static const Color primaryDark = AppTokens.primaryDark;
  static const Color accent = AppTokens.accent;
  static const Color softBg = AppTokens.softBg;
  static const Color kidBg = AppTokens.kidBg;
  static const Color success = AppTokens.success;
  static const Color danger = AppTokens.danger;

  static ThemeData light() {
    final base = ColorScheme.fromSeed(
      seedColor: AppTokens.primary,
      primary: AppTokens.primary,
      secondary: AppTokens.accent,
      surface: Colors.white,
      brightness: Brightness.light,
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      borderSide: BorderSide(color: Colors.grey.shade300),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: base,
      scaffoldBackgroundColor: AppTokens.softBg,
      primaryColor: AppTokens.primary,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppTokens.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppTokens.primary, width: 1.6),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppTokens.danger),
        ),
        hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 15),
        labelStyle: TextStyle(color: Colors.grey.shade700),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTokens.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd)),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd)),
        margin: const EdgeInsets.symmetric(vertical: 6),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
