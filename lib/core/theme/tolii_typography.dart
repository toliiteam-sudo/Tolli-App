import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants/app_colors.dart';

/// Single source of truth for TOLII typography using **Inter**.
///
/// Design token scale:
/// - Main screen heading: 22px / w700
/// - Section heading:     18px / w600
/// - Card title:          16px / w600
/// - Body text:           14px / w400
/// - Supporting text:     12px / w400
/// - Primary button:      14px / w600
/// - Secondary button:    14px / w500
/// - Text button:         14px / w500
/// - Input text / hint:   14px / w400
/// - Navigation label:    11px / w500
/// - Small metadata:      11px / w400
class ToliiTypography {
  ToliiTypography._();

  static const Color _textDark = Color(0xFF101828);
  static const Color _textSecondary = Color(0xFF667085);
  static const Color _textMuted = Color(0xFF94A3B8);

  // Core hierarchy
  static TextStyle get screenHeading => GoogleFonts.inter(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.3,
        color: _textDark,
      );

  static TextStyle get sectionHeading => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: -0.2,
        color: _textDark,
      );

  static TextStyle get cardTitle => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: -0.1,
        color: _textDark,
      );

  static TextStyle get body => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: _textDark,
      );

  static TextStyle get supporting => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: _textSecondary,
      );

  // Buttons
  static TextStyle get primaryButton => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0.1,
        color: AppColors.textWhite,
      );

  static TextStyle get secondaryButton => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: _textDark,
      );

  static TextStyle get textButton => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: AppColors.primary,
      );

  // Forms & Inputs
  static TextStyle get inputLabel => GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: _textSecondary,
      );

  static TextStyle get inputText => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: _textDark,
      );

  static TextStyle get inputHint => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: _textMuted,
      );

  static TextStyle get error => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: AppColors.errorRed,
      );

  // Navigation & Metadata
  static TextStyle get navLabel => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: _textSecondary,
      );

  static TextStyle get metadata => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w400,
        height: 1.3,
        color: _textSecondary,
      );

  // Semantic helpers
  static TextStyle get price => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: AppColors.primary,
      );

  static TextStyle get rating => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: const Color(0xFF047857),
      );

  static TextStyle get otpDigit => GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: _textDark,
      );

  static TextTheme get textTheme => TextTheme(
        headlineMedium: screenHeading,
        headlineSmall: screenHeading,
        titleLarge: sectionHeading,
        titleMedium: cardTitle,
        titleSmall: inputLabel,
        bodyLarge: body,
        bodyMedium: body,
        bodySmall: supporting,
        labelLarge: primaryButton,
        labelMedium: navLabel,
        labelSmall: metadata,
      );
}
