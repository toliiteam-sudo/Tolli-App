import 'package:flutter/material.dart';
import '../constants/app_typography.dart';
import '../core/theme/tolii_colors.dart';

/// Bold, big, low-opacity, left-aligned editorial footer inspired by modern
/// consumer apps ("Made with ♥ by Team TOLII").
class ToliFooter extends StatelessWidget {
  final String version;
  final double topPadding;
  final double bottomPadding;

  const ToliFooter({
    super.key,
    this.version = 'v1.0.0',
    this.topPadding = 32.0,
    this.bottomPadding = 96.0,
  });

  @override
  Widget build(BuildContext context) {
    final baseInk = context.isDarkMode ? Colors.white : const Color(0xFF0F172A);

    return Padding(
      padding: EdgeInsets.fromLTRB(4, topPadding, 8, bottomPadding),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Made with',
              style: AppTypography.headline.copyWith(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                height: 1.04,
                letterSpacing: -1.1,
                color: baseInk.withValues(alpha: 0.14),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'love ',
                  style: AppTypography.headline.copyWith(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    height: 1.04,
                    letterSpacing: -1.1,
                    color: baseInk.withValues(alpha: 0.14),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.favorite_rounded,
                    size: 28,
                    color: const Color(0xFFEF4444).withValues(alpha: 0.34),
                  ),
                ),
              ],
            ),
            Text(
              'by team TOLII.',
              style: AppTypography.headline.copyWith(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                height: 1.04,
                letterSpacing: -1.1,
                color: baseInk.withValues(alpha: 0.20),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: 32,
              height: 2.5,
              decoration: BoxDecoration(
                color: baseInk.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Crafted for real-life plans  ·  $version',
              style: AppTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: baseInk.withValues(alpha: 0.32),
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
