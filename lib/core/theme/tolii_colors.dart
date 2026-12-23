import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';

/// Semantic Light palette tokens for TOLII (Dark theme removed).
class ToliiColors {
  ToliiColors._();

  static const Color lightBg = Color(0xFFF8FAFC);
  static const Color lightBgSecondary = Color(0xFFF1F5F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightElevated = Color(0xFFFFFFFF);
  static const Color lightInput = Color(0xFFFFFFFF);
  static const Color lightModal = Color(0xFFFFFFFF);
  static const Color lightBottomNav = Color(0xFFFFFFFF);
  static const Color lightPrimary = AppColors.primary; // #063E9E
  static const Color lightPrimarySoft = AppColors.primarySoft; // #E8EFFC
  static const Color lightTextPrimary = Color(0xFF101828);
  static const Color lightTextSecondary = Color(0xFF667085);
  static const Color lightTextTertiary = Color(0xFF94A3B8);
  static const Color lightHint = Color(0xFF94A3B8);
  static const Color lightDisabled = Color(0xFF9CA3AF);
  static const Color lightDivider = Color(0xFFE5E7EB);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightSuccess = Color(0xFF059669);
  static const Color lightWarning = Color(0xFFD97706);
  static const Color lightError = Color(0xFFDC2626);
}

/// Convenient semantic color lookups returning TOLII's clean Light palette.
extension ToliiThemeContext on BuildContext {
  bool get isDarkMode => false;

  Color get toliiBg => ToliiColors.lightBg;
  Color get toliiBgSecondary => ToliiColors.lightBgSecondary;
  Color get toliiSurface => ToliiColors.lightSurface;
  Color get toliiElevated => ToliiColors.lightElevated;
  Color get toliiInput => ToliiColors.lightInput;
  Color get toliiModal => ToliiColors.lightModal;
  Color get toliiBottomNav => ToliiColors.lightBottomNav;
  Color get toliiPrimary => ToliiColors.lightPrimary;
  Color get toliiPrimarySoft => ToliiColors.lightPrimarySoft;
  Color get toliiTextPrimary => ToliiColors.lightTextPrimary;
  Color get toliiTextSecondary => ToliiColors.lightTextSecondary;
  Color get toliiTextMuted => ToliiColors.lightTextTertiary;
  Color get toliiHint => ToliiColors.lightHint;
  Color get toliiDisabled => ToliiColors.lightDisabled;
  Color get toliiDivider => ToliiColors.lightDivider;
  Color get toliiBorder => ToliiColors.lightBorder;
  Color get toliiSuccess => ToliiColors.lightSuccess;
  Color get toliiWarning => ToliiColors.lightWarning;
  Color get toliiError => ToliiColors.lightError;
}
