import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_assets.dart';
import '../constants/app_colors.dart';
import '../core/theme/tolii_colors.dart';
import '../controllers/notification_controller.dart';

class CustomBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onPlusPressed;

  const CustomBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.onPlusPressed,
  });

  /// Maps nav tab index (0, 1, 3, 4) to slot position (0..4) inside the 5-slot Row.
  int _slotForIndex(int idx) {
    if (idx == 0 || idx == 1 || idx == 3 || idx == 4) return idx;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final activeSlot = _slotForIndex(currentIndex);

    return SafeArea(
      bottom: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: context.toliiBottomNav,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: context.toliiBorder,
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: context.isDarkMode
                    ? const Color(0x45000000)
                    : const Color(0x18000000),
                blurRadius: 20,
                spreadRadius: 0,
                offset: const Offset(0, 8),
              ),
              const BoxShadow(
                color: Color(0x08063E9E),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / 5.0;
              final alignmentX = -1.0 + (2.0 * activeSlot / 4.0);

              return Stack(
                alignment: Alignment.center,
                children: [
                  // Smooth sliding active pill (matches Sports | Cafés | Outings)
                  if (currentIndex != 2)
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(alignmentX, 0),
                      child: SizedBox(
                        width: slotWidth,
                        height: 44,
                        child: Center(
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: context.toliiPrimarySoft,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x12063E9E),
                                  blurRadius: 8,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // 1. Home (Index 0)
                      _buildNavIcon(
                        context,
                        index: 0,
                        asset: AppAssets.homeNavPng,
                      ),

                      // 2. Explore (Index 1)
                      _buildNavIcon(
                        context,
                        index: 1,
                        asset: AppAssets.activitiesNavPng,
                      ),

                      // 3. Center "+" Create Button (Index 2)
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            if (onPlusPressed != null) {
                              onPlusPressed!();
                            } else {
                              onTap(2);
                            }
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Center(
                            child: Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x35063E9E),
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // 4. Discover / Venues (Index 3)
                      _buildNavIcon(
                        context,
                        index: 3,
                        asset: AppAssets.venuesNavPng,
                      ),

                      // 5. Community / Messages (Index 4) with live unread chat badge
                      Expanded(
                        child: ListenableBuilder(
                          listenable: NotificationController.instance,
                          builder: (context, _) {
                            return _buildNavIconCell(
                              context,
                              index: 4,
                              asset: AppAssets.communityNavPng,
                              badgeCount:
                                  NotificationController.instance.totalUnreadChatCount,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildNavIcon(
    BuildContext context, {
    required int index,
    String? asset,
    IconData? iconData,
  }) {
    return Expanded(
      child: _buildNavIconCell(
        context,
        index: index,
        asset: asset,
        iconData: iconData,
      ),
    );
  }

  Widget _buildNavIconCell(
    BuildContext context, {
    required int index,
    String? asset,
    IconData? iconData,
    int badgeCount = 0,
  }) {
    final isSelected = currentIndex == index;
    final color = isSelected ? context.toliiPrimary : context.toliiTextMuted;

    IconData fallbackIconForIndex(int idx) {
      switch (idx) {
        case 0:
          return Icons.home_rounded;
        case 1:
          return Icons.explore_rounded;
        case 3:
          return Icons.stadium_outlined;
        case 4:
          return Icons.forum_rounded;
        default:
          return Icons.grid_view_rounded;
      }
    }

    final Widget iconWidget = iconData != null
        ? Icon(
            iconData,
            size: 24,
            color: color,
          )
        : Image.asset(
            asset!,
            width: 24,
            height: 24,
            fit: BoxFit.contain,
            color: color,
            errorBuilder: (ctx, err, stack) => Icon(
              fallbackIconForIndex(index),
              size: 22,
              color: color,
            ),
          );

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap(index);
      },
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: AnimatedScale(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          scale: isSelected ? 1.12 : 0.96,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  iconWidget,
                  if (badgeCount > 0)
                    Positioned(
                      top: -5,
                      right: -7,
                      child: Container(
                        constraints:
                            const BoxConstraints(minWidth: 16, minHeight: 16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          badgeCount > 9 ? '9+' : '$badgeCount',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
