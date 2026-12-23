import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';

/// Displays a coupon's unique redemption pass with a deterministic high-contrast
/// matrix visual and a copyable alphanumeric code for café staff verification.
///
/// NOTE: For full ISO/IEC 18004 camera-scannable QR encoding in production,
/// swap `_DeterministicCodeMatrix` for `QrImageView` after adding `qr_flutter`.
class CafeQrWidget extends StatelessWidget {
  final String payload;
  final String redemptionCode;
  final double size;

  const CafeQrWidget({
    super.key,
    required this.payload,
    required this.redemptionCode,
    this.size = 188,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size + 24,
          height: size + 24,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: CustomPaint(
            size: Size(size, size),
            painter: _DeterministicCodeMatrixPainter(
              data: payload.trim().isNotEmpty ? payload.trim() : redemptionCode.trim(),
            ),
          ),
        ),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            Clipboard.setData(ClipboardData(text: redemptionCode));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Code $redemptionCode copied'),
                backgroundColor: AppColors.primary,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  redemptionCode,
                  style: AppTypography.titleMedium.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(
                  Icons.copy_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DeterministicCodeMatrixPainter extends CustomPainter {
  final String data;
  static const int _gridSize = 21;

  _DeterministicCodeMatrixPainter({required this.data});

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _gridSize;
    final darkPaint = Paint()..color = const Color(0xFF0F172A);
    final accentPaint = Paint()..color = AppColors.primary;

    final bytes = utf8.encode(data);
    int hash = 0x811c9dc5;
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }

    // Draw 3 finder squares
    void drawFinder(int ox, int oy) {
      for (int y = 0; y < 7; y++) {
        for (int x = 0; x < 7; x++) {
          final isOuter = x == 0 || x == 6 || y == 0 || y == 6;
          final isInner = x >= 2 && x <= 4 && y >= 2 && y <= 4;
          if (isOuter || isInner) {
            canvas.drawRect(
              Rect.fromLTWH((ox + x) * cell, (oy + y) * cell, cell, cell),
              isInner ? accentPaint : darkPaint,
            );
          }
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(_gridSize - 7, 0);
    drawFinder(0, _gridSize - 7);

    // Timing patterns
    for (int i = 8; i < _gridSize - 8; i++) {
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(i * cell, 6 * cell, cell, cell), darkPaint);
        canvas.drawRect(Rect.fromLTWH(6 * cell, i * cell, cell, cell), darkPaint);
      }
    }

    // Deterministic data modules
    bool inReserved(int x, int y) {
      if (x < 8 && y < 8) return true;
      if (x >= _gridSize - 8 && y < 8) return true;
      if (x < 8 && y >= _gridSize - 8) return true;
      if (x == 6 || y == 6) return true;
      return false;
    }

    int seed = hash == 0 ? 0x13579BDF : hash;
    for (int y = 0; y < _gridSize; y++) {
      for (int x = 0; x < _gridSize; x++) {
        if (inReserved(x, y)) continue;
        seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF;
        final byteIdx = (x + y * _gridSize) % (bytes.isEmpty ? 1 : bytes.length);
        final b = bytes.isEmpty ? 0 : bytes[byteIdx];
        final bit = ((seed >> 16) ^ b ^ (x * 7 + y * 13)) & 1;
        if (bit == 1) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x * cell + 0.4, y * cell + 0.4, cell - 0.8, cell - 0.8),
              Radius.circular(cell * 0.16),
            ),
            darkPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DeterministicCodeMatrixPainter oldDelegate) {
    return oldDelegate.data != data;
  }
}
