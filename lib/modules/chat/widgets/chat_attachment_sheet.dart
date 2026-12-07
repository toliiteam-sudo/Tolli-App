import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';

/// Floating attachment tray inside chat (Camera, Gallery Photo, Video, Poll, Location).
class ChatAttachmentSheet extends StatelessWidget {
  final VoidCallback onCameraPhoto;
  final VoidCallback onGalleryPhoto;
  final VoidCallback onVideo;
  final VoidCallback onPoll;
  final VoidCallback onLocation;

  const ChatAttachmentSheet({
    super.key,
    required this.onCameraPhoto,
    required this.onGalleryPhoto,
    required this.onVideo,
    required this.onPoll,
    required this.onLocation,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _item(Icons.camera_alt_rounded, 'Camera', onCameraPhoto),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          _item(Icons.photo_library_rounded, 'Photo', onGalleryPhoto),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          _item(Icons.videocam_rounded, 'Video', onVideo),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          _item(Icons.poll_rounded, 'Poll (Vote)', onPoll),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          _item(Icons.location_on_rounded, 'Location', onLocation),
        ],
      ),
    );
  }

  Widget _item(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySubtitle.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
