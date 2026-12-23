import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../core/theme/tolii_typography.dart';
import '../../../models/chat_message_model.dart';

/// Quoted message preview bar shown either above the composer (with cancel)
/// or inside a message bubble.
class ChatReplyPreviewCard extends StatelessWidget {
  final ChatReplyPreview preview;
  final bool onOutgoingBubble;
  final VoidCallback? onCancel;
  final VoidCallback? onTap;

  const ChatReplyPreviewCard({
    super.key,
    required this.preview,
    this.onOutgoingBubble = false,
    this.onCancel,
    this.onTap,
  });

  Uint8List? _tryDecodeDataUri(String url) {
    if (!url.startsWith('data:')) return null;
    final commaIdx = url.indexOf(',');
    if (commaIdx < 0 || commaIdx + 1 >= url.length) return null;
    try {
      return base64Decode(url.substring(commaIdx + 1));
    } catch (_) {
      return null;
    }
  }

  IconData? _typeIcon() {
    switch (preview.type) {
      case 'image':
        return Icons.photo_rounded;
      case 'video':
        return Icons.videocam_rounded;
      case 'location':
        return Icons.location_on_rounded;
      case 'poll':
        return Icons.poll_rounded;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final Color accentColor = onOutgoingBubble
        ? Colors.white.withValues(alpha: 0.9)
        : ToliiColors.lightPrimary;
    final Color bgColor = onOutgoingBubble
        ? Colors.white.withValues(alpha: 0.14)
        : (isDark ? const Color(0xFF262626) : const Color(0xFFF1F5F9));
    final Color titleColor = onOutgoingBubble
        ? Colors.white
        : ToliiColors.lightPrimary;
    final Color subtitleColor = onOutgoingBubble
        ? Colors.white.withValues(alpha: 0.82)
        : (isDark ? const Color(0xFFB3B3B3) : const Color(0xFF475569));

    final icon = _typeIcon();
    final mediaUrl = preview.mediaUrl ?? '';
    final hasThumbnail = preview.isImage && mediaUrl.isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: onCancel != null ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Container(width: 3.5, color: accentColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        preview.senderName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ToliiTypography.metadata.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            Icon(icon, size: 13, color: subtitleColor),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(
                              preview.displayText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ToliiTypography.supporting.copyWith(
                                fontSize: 12,
                                color: subtitleColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (hasThumbnail) _buildThumbnail(mediaUrl),
              if (onCancel != null)
                IconButton(
                  onPressed: onCancel,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: subtitleColor,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail(String url) {
    final mem = _tryDecodeDataUri(url);
    return SizedBox(
      width: 42,
      height: 42,
      child: mem != null
          ? Image.memory(
              mem,
              fit: BoxFit.cover,
              cacheWidth: 120,
              cacheHeight: 120,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            )
          : Image.network(
              url,
              fit: BoxFit.cover,
              cacheWidth: 120,
              cacheHeight: 120,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    );
  }
}
