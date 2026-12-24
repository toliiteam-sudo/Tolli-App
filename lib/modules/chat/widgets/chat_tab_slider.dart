import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../core/theme/tolii_colors.dart';
import '../models/chat_module_models.dart';

/// Animated segmented slide bar switching between Active Activity Chats and Communities.
class ChatTabSlider extends StatelessWidget {
  final ChatFilterTab selectedTab;
  final int activityCount;
  final int communityCount;
  final int activityUnreadCount;
  final int communityUnreadCount;
  final ValueChanged<ChatFilterTab> onTabChanged;

  const ChatTabSlider({
    super.key,
    required this.selectedTab,
    required this.activityCount,
    required this.communityCount,
    this.activityUnreadCount = 0,
    this.communityUnreadCount = 0,
    required this.onTabChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isActivities = selectedTab == ChatFilterTab.activities;

    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.toliiBgSecondary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.toliiBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final halfWidth = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: isActivities
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: Container(
                  width: halfWidth,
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
                children: [
                  _buildSegment(
                    label: 'Activities',
                    count: activityCount,
                    unreadCount: activityUnreadCount,
                    selected: isActivities,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onTabChanged(ChatFilterTab.activities);
                    },
                  ),
                  _buildSegment(
                    label: 'Communities',
                    count: communityCount,
                    unreadCount: communityUnreadCount,
                    selected: !isActivities,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onTabChanged(ChatFilterTab.communities);
                    },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSegment({
    required String label,
    required int count,
    int unreadCount = 0,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTypography.titleMedium.copyWith(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? AppColors.primary : const Color(0xFF667085),
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary.withValues(alpha: 0.12)
                        : const Color(0xFFCBD5E1).withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? AppColors.primary : const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
              if (unreadCount > 0) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
