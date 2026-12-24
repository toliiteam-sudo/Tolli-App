import 'package:flutter/material.dart';
import '../core/theme/tolii_typography.dart';

/// Backward-compatible alias delegating every token to [ToliiTypography].
/// Prefer [ToliiTypography] in new code.
class AppTypography {
  AppTypography._();

  static TextStyle get headline => ToliiTypography.screenHeading;
  static TextStyle get titleLarge => ToliiTypography.sectionHeading;
  static TextStyle get titleMedium => ToliiTypography.cardTitle;
  static TextStyle get bodySubtitle => ToliiTypography.supporting;
  static TextStyle get bodyMedium => ToliiTypography.body;
  static TextStyle get bodyText => ToliiTypography.body;
  static TextStyle get labelMedium => ToliiTypography.inputLabel;
  static TextStyle get inputLabel => ToliiTypography.inputLabel;
  static TextStyle get inputText => ToliiTypography.inputText;
  static TextStyle get buttonText => ToliiTypography.primaryButton;
  static TextStyle get errorText => ToliiTypography.error;
  static TextStyle get caption => ToliiTypography.supporting;
  static TextStyle get linkText => ToliiTypography.textButton;
  static TextStyle get otpDigit => ToliiTypography.otpDigit;
}
