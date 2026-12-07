import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../models/chat_module_models.dart';

/// Shared Location card bubble with coordinates and tap-to-view interactive map callback.
class ChatLocationBubble extends StatelessWidget {
  final ChatLocationData location;
  final bool isMe;
  final VoidCallback onTap;

  const ChatLocationBubble({
    super.key,
    required this.location,
    required this.isMe,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isMe ? AppColors.primary : Colors.white;
    final titleColor = isMe ? Colors.white : const Color(0xFF0F172A);
    final subColor = isMe ? Colors.white.withValues(alpha: 0.82) : const Color(0xFF64748B);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.74,
        ),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
          border: isMe ? null : Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 82,
              width: double.infinity,
              decoration: BoxDecoration(
                color: isMe ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.map_rounded,
                    size: 46,
                    color: isMe
                        ? Colors.white.withValues(alpha: 0.25)
                        : AppColors.primary.withValues(alpha: 0.2),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 28,
                        color: isMe ? Colors.white : const Color(0xFFDC2626),
                      ),
                      Text(
                        '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isMe ? Colors.white : const Color(0xFF334155),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              location.name,
              style: AppTypography.titleMedium.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
            ),
            if (location.address.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                location.address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: subColor),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Tap to open map',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: isMe ? const Color(0xFFBAE6FD) : AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
