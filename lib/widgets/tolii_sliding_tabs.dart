import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../core/theme/tolii_colors.dart';

class ToliiTabItem {
  final String label;
  final IconData? icon;
  final int? badgeCount;

  const ToliiTabItem({
    required this.label,
    this.icon,
    this.badgeCount,
  });
}

/// Unified sliding-pill segmented tab control matching Discover's
/// animated `Sports | Cafés | Outings` selector across the entire app.
class ToliiSlidingTabs extends StatelessWidget {
  final List<ToliiTabItem> items;
  final int activeIndex;
  final ValueChanged<int> onSelected;
  final double height;

  const ToliiSlidingTabs({
    super.key,
    required this.items,
    required this.activeIndex,
    required this.onSelected,
    this.height = 48,
  });

  @override
  Widget build(BuildContext context) {
    final safeCount = items.isEmpty ? 1 : items.length;
    final clampedIndex = activeIndex.clamp(0, safeCount - 1);
    final alignmentX =
        safeCount == 1 ? 0.0 : -1.0 + (2.0 * clampedIndex / (safeCount - 1));

    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.toliiBgSecondary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.toliiBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = constraints.maxWidth / safeCount;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment(alignmentX, 0),
                child: Container(
                  width: pillWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: context.toliiSurface,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14063E9E),
                        blurRadius: 10,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: List.generate(items.length, (index) {
                  final item = items[index];
                  final active = index == clampedIndex;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onSelected(index);
                      },
                      child: Center(
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          scale: active ? 1.03 : 0.97,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item.icon != null) ...[
                                Icon(
                                  item.icon,
                                  size: height >= 50 ? 19 : 16,
                                  color: active
                                      ? context.toliiPrimary
                                      : context.toliiTextSecondary,
                                ),
                                const SizedBox(width: 5),
                              ],
                              Flexible(
                                child: Text(
                                  item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.titleMedium.copyWith(
                                    fontSize: 14,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: active
                                        ? context.toliiPrimary
                                        : context.toliiTextSecondary,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                              ),
                              if (item.badgeCount != null &&
                                  item.badgeCount! > 0) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? AppColors.primarySoft
                                        : const Color(0xFFE2E8F0),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${item.badgeCount}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: active
                                          ? AppColors.primary
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}
