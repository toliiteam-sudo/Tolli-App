import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'tolii_colors.dart';
import 'tolii_typography.dart';

/// Centralized Material 3 Light theme for TOLII.
class ToliiTheme {
  ToliiTheme._();

  /// System status bar & bottom navigation overlay style (Light mode).
  static SystemUiOverlayStyle overlayStyle([bool isDark = false]) {
    return const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: ToliiColors.lightBottomNav,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarDividerColor: ToliiColors.lightBorder,
    );
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: ToliiColors.lightBg,
      colorScheme: const ColorScheme.light(
        primary: ToliiColors.lightPrimary,
        onPrimary: Colors.white,
        secondary: ToliiColors.lightPrimary,
        surface: ToliiColors.lightSurface,
        onSurface: ToliiColors.lightTextPrimary,
        error: ToliiColors.lightError,
        outline: ToliiColors.lightBorder,
      ),
      textTheme: ToliiTypography.textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: ToliiColors.lightSurface,
        foregroundColor: ToliiColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: overlayStyle(),
        titleTextStyle: ToliiTypography.sectionHeading
            .copyWith(color: ToliiColors.lightTextPrimary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ToliiColors.lightPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: ToliiTypography.primaryButton,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ToliiColors.lightTextPrimary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: const BorderSide(color: ToliiColors.lightBorder),
          textStyle: ToliiTypography.secondaryButton,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ToliiColors.lightPrimary,
          textStyle: ToliiTypography.textButton,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: ToliiTypography.inputHint,
        labelStyle: ToliiTypography.inputLabel,
        errorStyle: ToliiTypography.error,
      ),
      dividerTheme: const DividerThemeData(
        color: ToliiColors.lightDivider,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ToliiColors.lightModal,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: ToliiTypography.sectionHeading,
        contentTextStyle: ToliiTypography.body,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: ToliiColors.lightModal,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ToliiColors.lightPrimary,
        contentTextStyle:
            ToliiTypography.supporting.copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      cardTheme: CardThemeData(
        color: ToliiColors.lightSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: ToliiColors.lightBorder),
        ),
      ),
    );
  }
}
