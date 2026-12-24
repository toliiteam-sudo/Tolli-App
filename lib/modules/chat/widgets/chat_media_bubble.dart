import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../models/chat_module_models.dart';

/// Photo & Video media attachment bubble supporting HTTPS URLs and base64 fallback URIs.
class ChatMediaBubble extends StatelessWidget {
  final ChatMessageModel message;

  const ChatMediaBubble({
    super.key,
    required this.message,
  });

  static final Map<String, Uint8List> _dataUriCache = {};
  static const int _maxDataUriCacheEntries = 32;

  Uint8List? _tryDecodeDataUri(String url) {
    if (!url.startsWith('data:')) return null;
    final cached = _dataUriCache[url];
    if (cached != null) return cached;
    final commaIdx = url.indexOf(',');
    if (commaIdx < 0 || commaIdx + 1 >= url.length) return null;
    try {
      final decoded = base64Decode(url.substring(commaIdx + 1));
      if (_dataUriCache.length >= _maxDataUriCacheEntries) {
        _dataUriCache.remove(_dataUriCache.keys.first);
      }
      _dataUriCache[url] = decoded;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = message.mediaUrl ?? message.imageUrl ?? '';
    if (message.isVideo) {
      return _buildVideoCard(context, url);
    }
    return _buildImageCard(context, url);
  }

  Widget _buildImageWidget(String url, {required BoxFit fit, int? cacheWidth}) {
    final memoryBytes = _tryDecodeDataUri(url);
    if (memoryBytes != null) {
      return Image.memory(
        memoryBytes,
        fit: fit,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => _brokenImagePlaceholder(),
      );
    }
    return Image.network(
      url,
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return Container(
          height: 180,
          color: const Color(0xFFF1F5F9),
          child: const Center(
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) => _brokenImagePlaceholder(),
    );
  }

  Widget _brokenImagePlaceholder() {
    return Container(
      height: 140,
      color: const Color(0xFFF1F5F9),
      alignment: Alignment.center,
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image_rounded, color: Color(0xFF94A3B8)),
          SizedBox(width: 6),
          Text('Failed to load image', style: TextStyle(color: Color(0xFF64748B), fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildImageCard(BuildContext context, String url) {
    return GestureDetector(
      onTap: () {
        if (url.isEmpty) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(
                backgroundColor: Colors.black,
                iconTheme: const IconThemeData(color: Colors.white),
                elevation: 0,
              ),
              body: Center(
                child: InteractiveViewer(
                  child: _buildImageWidget(url, fit: BoxFit.contain),
                ),
              ),
            ),
          ),
        );
      },
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.72,
          maxHeight: 260,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: _buildImageWidget(url, fit: BoxFit.cover, cacheWidth: 720),
        ),
      ),
    );
  }

  Widget _buildVideoCard(BuildContext context, String url) {
    final isMe = message.isMe;
    return GestureDetector(
      onTap: () {
        if (url.isEmpty) return;
        // ignore: deprecated_member_use
        Share.share(url, subject: message.mediaName ?? 'Shared Video');
      },
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.72,
        ),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isMe ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: isMe ? null : Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isMe ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFEFF6FF),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.play_arrow_rounded,
                size: 26,
                color: isMe ? Colors.white : AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.mediaName?.isNotEmpty == true ? message.mediaName! : 'Video Attachment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleMedium.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isMe ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap to open or share video',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isMe ? Colors.white.withValues(alpha: 0.8) : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
