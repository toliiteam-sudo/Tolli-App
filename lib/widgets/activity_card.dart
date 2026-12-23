import 'package:flutter/material.dart';
import '../constants/app_typography.dart';
import '../core/theme/tolii_colors.dart';
import '../models/activity_model.dart';
import '../views/activity_detail_screen.dart';
import 'avatar_stack.dart';

class ActivityCard extends StatelessWidget {
  final ActivityModel activity;
  final VoidCallback? onTap;

  const ActivityCard({
    super.key,
    required this.activity,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: context.toliiBorder,
          width: 1.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap ?? () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ActivityDetailScreen(activity: activity),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Sport Icon + Title & Subtitle + Skill Badge
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: context.toliiElevated,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.all(8),
                      alignment: Alignment.center,
                      child: Image.asset(
                        activity.iconAsset,
                        fit: BoxFit.contain,
                        errorBuilder: (ctx, err, stack) => Icon(
                          Icons.sports_rounded,
                          size: 24,
                          color: context.toliiPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activity.title,
                            style: AppTypography.titleMedium.copyWith(
                              color: context.toliiTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            activity.displaySubtitle,
                            style: AppTypography.caption.copyWith(
                              color: context.toliiTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Skill Level Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.isDarkMode
                            ? context.toliiElevated
                            : activity.skillLevel.backgroundColor,
                        borderRadius: BorderRadius.circular(8),
                        border: context.isDarkMode
                            ? Border.all(color: context.toliiBorder)
                            : null,
                      ),
                      child: Text(
                        activity.skillLevel.label,
                        style: AppTypography.caption.copyWith(
                          color: context.isDarkMode
                              ? context.toliiTextSecondary
                              : activity.skillLevel.textColor,
                          fontWeight: FontWeight.w500,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Middle Stats Row: Avatars + Player Count & Price
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const AvatarStack(count: 3, avatarSize: 20),
                        const SizedBox(width: 8),
                        Text(
                          activity.playersText,
                          style: AppTypography.titleMedium.copyWith(
                            fontSize: 13.5,
                            color: context.toliiTextPrimary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      activity.priceText,
                      style: AppTypography.titleMedium.copyWith(
                        fontSize: 14,
                        color: context.toliiPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Progress Bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: activity.progress,
                    minHeight: 5,
                    backgroundColor: context.toliiDivider,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      context.toliiPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Bottom Note
                Text(
                  activity.note,
                  style: AppTypography.caption.copyWith(
                    color: context.toliiTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
