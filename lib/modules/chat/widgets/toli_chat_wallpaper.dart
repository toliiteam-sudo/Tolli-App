import 'package:flutter/material.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../models/activity_model.dart';

enum ChatWallpaperTheme {
  football,
  cricket,
  badminton,
  fitness,
  cafe,
  outings,
  music,
  general,
}

/// Resolves a distinctive doodle wallpaper theme from a chat/community title
/// and optional [SportCategory].
ChatWallpaperTheme resolveChatWallpaperTheme({
  required String title,
  SportCategory? sportCategory,
}) {
  final t = title.trim().toLowerCase();
  if (t.contains('football') || t.contains('soccer') || sportCategory == SportCategory.football) {
    return ChatWallpaperTheme.football;
  }
  if (t.contains('cricket') || sportCategory == SportCategory.boxCricket) {
    return ChatWallpaperTheme.cricket;
  }
  if (t.contains('badminton') ||
      t.contains('shuttle') ||
      t.contains('pickleball') ||
      t.contains('tennis') ||
      sportCategory == SportCategory.badminton ||
      sportCategory == SportCategory.pickleball) {
    return ChatWallpaperTheme.badminton;
  }
  if (t.contains('run') ||
      t.contains('jog') ||
      t.contains('gym') ||
      t.contains('fit') ||
      t.contains('yoga') ||
      sportCategory == SportCategory.running ||
      sportCategory == SportCategory.gym ||
      sportCategory == SportCategory.yoga) {
    return ChatWallpaperTheme.fitness;
  }
  if (t.contains('cafe') ||
      t.contains('café') ||
      t.contains('coffee') ||
      t.contains('tea') ||
      t.contains('dessert') ||
      t.contains('bakery') ||
      sportCategory == SportCategory.cafeHangout) {
    return ChatWallpaperTheme.cafe;
  }
  if (t.contains('music') ||
      t.contains('jam') ||
      t.contains('sing') ||
      t.contains('dance') ||
      sportCategory == SportCategory.dance) {
    return ChatWallpaperTheme.music;
  }
  if (t.contains('walk') ||
      t.contains('hike') ||
      t.contains('trek') ||
      t.contains('park') ||
      t.contains('beach') ||
      t.contains('photo') ||
      t.contains('sunset') ||
      t.contains('cycl') ||
      t.contains('outing') ||
      sportCategory == SportCategory.walking ||
      sportCategory == SportCategory.hiking ||
      sportCategory == SportCategory.cycling ||
      sportCategory == SportCategory.photography) {
    return ChatWallpaperTheme.outings;
  }
  return ChatWallpaperTheme.general;
}

/// Community-aware repeating doodle wallpaper inspired by modern WhatsApp
/// chat backgrounds with an original TOLII visual identity.
class ToliCommunityChatWallpaper extends StatelessWidget {
  final Widget child;
  final ChatWallpaperTheme theme;

  const ToliCommunityChatWallpaper({
    super.key,
    required this.child,
    this.theme = ChatWallpaperTheme.general,
  });

  factory ToliCommunityChatWallpaper.forRoom({
    Key? key,
    required String title,
    SportCategory? sportCategory,
    required Widget child,
  }) {
    return ToliCommunityChatWallpaper(
      key: key,
      theme: resolveChatWallpaperTheme(
        title: title,
        sportCategory: sportCategory,
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final Color baseColor = isDark ? const Color(0xFF121212) : const Color(0xFFF3F5F8);
    final Color strokeColor = isDark
        ? Colors.white.withValues(alpha: 0.055)
        : const Color(0xFF64748B).withValues(alpha: 0.11);
    final Color accentStrokeColor = isDark
        ? Colors.white.withValues(alpha: 0.04)
        : ToliiColors.lightPrimary.withValues(alpha: 0.085);
    final Color dotColor = isDark
        ? Colors.white.withValues(alpha: 0.032)
        : const Color(0xFF64748B).withValues(alpha: 0.075);

    return ColoredBox(
      color: baseColor,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _CommunityDoodlePainter(
                    theme: theme,
                    strokeColor: strokeColor,
                    accentStrokeColor: accentStrokeColor,
                    dotColor: dotColor,
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Backward-compatible alias for existing callers/tests.
class ToliChatWallpaper extends StatelessWidget {
  final Widget child;
  final ChatWallpaperTheme theme;

  const ToliChatWallpaper({
    super.key,
    required this.child,
    this.theme = ChatWallpaperTheme.general,
  });

  @override
  Widget build(BuildContext context) {
    return ToliCommunityChatWallpaper(theme: theme, child: child);
  }
}

class _CommunityDoodlePainter extends CustomPainter {
  final ChatWallpaperTheme theme;
  final Color strokeColor;
  final Color accentStrokeColor;
  final Color dotColor;

  const _CommunityDoodlePainter({
    required this.theme,
    required this.strokeColor,
    required this.accentStrokeColor,
    required this.dotColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double cellW = 108;
    const double cellH = 98;

    final Paint p = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Paint pa = Paint()
      ..color = accentStrokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Paint dot = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill;

    final int cols = (size.width / cellW).ceil() + 1;
    final int rows = (size.height / cellH).ceil() + 1;

    for (int r = 0; r < rows; r++) {
      final double offsetX = r.isOdd ? cellW * 0.5 : 0;
      for (int c = -1; c < cols; c++) {
        final double cx = c * cellW + offsetX + 30;
        final double cy = r * cellH + 30;
        final int variant = (r * 3 + c).abs() % 5;

        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(((variant - 2) * 0.11));

        if (variant == 4) {
          // Subtle TOLII emblem present across all communities
          _drawToliiMark(canvas, pa);
        } else {
          switch (theme) {
            case ChatWallpaperTheme.football:
              _drawFootballDoodle(canvas, variant, p, dot);
              break;
            case ChatWallpaperTheme.cricket:
              _drawCricketDoodle(canvas, variant, p, dot);
              break;
            case ChatWallpaperTheme.badminton:
              _drawBadmintonDoodle(canvas, variant, p, dot);
              break;
            case ChatWallpaperTheme.fitness:
              _drawFitnessDoodle(canvas, variant, p, dot);
              break;
            case ChatWallpaperTheme.cafe:
              _drawCafeDoodle(canvas, variant, p, dot);
              break;
            case ChatWallpaperTheme.outings:
              _drawOutingDoodle(canvas, variant, p, dot);
              break;
            case ChatWallpaperTheme.music:
              _drawMusicDoodle(canvas, variant, p, dot);
              break;
            case ChatWallpaperTheme.general:
              _drawGeneralDoodle(canvas, variant, p, dot);
              break;
          }
        }
        canvas.restore();

        canvas.drawCircle(Offset(cx + 46, cy + 22), 1.5, dot);
        canvas.drawCircle(Offset(cx - 22, cy + 40), 1.2, dot);
      }
    }
  }

  void _drawToliiMark(Canvas canvas, Paint p) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -11, 22, 22), const Radius.circular(6)),
      p,
    );
    canvas.drawLine(const Offset(-5.5, -4), const Offset(5.5, -4), p);
    canvas.drawLine(const Offset(0, -4), const Offset(0, 6), p);
    canvas.drawCircle(const Offset(4.5, 3.5), 1.2, p);
  }

  void _drawFootballDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      // Football outline
      canvas.drawCircle(Offset.zero, 9.5, p);
      final hex = Path()
        ..moveTo(0, -4)
        ..lineTo(3.8, -1.2)
        ..lineTo(2.4, 3.4)
        ..lineTo(-2.4, 3.4)
        ..lineTo(-3.8, -1.2)
        ..close();
      canvas.drawPath(hex, p);
    } else if (v == 1) {
      // Goalpost
      canvas.drawRect(const Rect.fromLTWH(-11, -7, 22, 13), p);
      canvas.drawLine(const Offset(-5.5, -7), const Offset(-5.5, 6), p);
      canvas.drawLine(const Offset(0, -7), const Offset(0, 6), p);
      canvas.drawLine(const Offset(5.5, -7), const Offset(5.5, 6), p);
      canvas.drawLine(const Offset(-11, -0.5), const Offset(11, -0.5), p);
    } else if (v == 2) {
      // Whistle
      canvas.drawCircle(const Offset(-3, 2), 6, p);
      canvas.drawLine(const Offset(1, -3), const Offset(10, -3), p);
      canvas.drawLine(const Offset(10, -3), const Offset(10, 1), p);
      canvas.drawLine(const Offset(3, 1), const Offset(10, 1), p);
      canvas.drawCircle(const Offset(-3, 2), 1.8, dot);
    } else {
      // Jersey outline
      final jersey = Path()
        ..moveTo(-5, -9)
        ..lineTo(-10, -5)
        ..lineTo(-7, -1)
        ..lineTo(-5, -3)
        ..lineTo(-5, 9)
        ..lineTo(5, 9)
        ..lineTo(5, -3)
        ..lineTo(7, -1)
        ..lineTo(10, -5)
        ..lineTo(5, -9)
        ..close();
      canvas.drawPath(jersey, p);
    }
  }

  void _drawCricketDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      // Cricket bat
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-3.5, -2, 7, 14), const Radius.circular(2)),
        p,
      );
      canvas.drawLine(const Offset(0, -2), const Offset(0, -11), p);
      canvas.drawLine(const Offset(-2, -11), const Offset(2, -11), p);
    } else if (v == 1) {
      // Stumps + bails
      canvas.drawLine(const Offset(-6, -8), const Offset(-6, 9), p);
      canvas.drawLine(const Offset(0, -8), const Offset(0, 9), p);
      canvas.drawLine(const Offset(6, -8), const Offset(6, 9), p);
      canvas.drawLine(const Offset(-7, -9), const Offset(7, -9), p);
    } else if (v == 2) {
      // Stitched cricket ball
      canvas.drawCircle(Offset.zero, 8, p);
      canvas.drawArc(const Rect.fromLTWH(-6, -8, 12, 16), -1.1, 2.2, false, p);
    } else {
      // Boundary pitch oval
      canvas.drawOval(const Rect.fromLTWH(-12, -8, 24, 16), p);
      canvas.drawRect(const Rect.fromLTWH(-2, -4, 4, 8), p);
    }
  }

  void _drawBadmintonDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      // Shuttlecock
      canvas.drawCircle(const Offset(0, 6), 3.2, p);
      final skirt = Path()
        ..moveTo(-2.5, 4)
        ..lineTo(-8, -8)
        ..lineTo(8, -8)
        ..lineTo(2.5, 4);
      canvas.drawPath(skirt, p);
      canvas.drawLine(const Offset(0, 3), const Offset(0, -8), p);
    } else if (v == 1) {
      // Racket
      canvas.drawOval(const Rect.fromLTWH(-6, -11, 12, 15), p);
      canvas.drawLine(const Offset(0, 4), const Offset(0, 12), p);
      canvas.drawLine(const Offset(-5, -3.5), const Offset(5, -3.5), p);
    } else if (v == 2) {
      // Court net
      canvas.drawRect(const Rect.fromLTWH(-12, -5, 24, 10), p);
      canvas.drawLine(const Offset(-12, 0), const Offset(12, 0), p);
      canvas.drawLine(const Offset(-4, -5), const Offset(-4, 5), p);
      canvas.drawLine(const Offset(4, -5), const Offset(4, 5), p);
    } else {
      // Ball
      canvas.drawCircle(Offset.zero, 7.5, p);
      canvas.drawCircle(const Offset(2.5, -2.5), 1.3, dot);
    }
  }

  void _drawFitnessDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      // Dumbbell
      canvas.drawLine(const Offset(-8, 0), const Offset(8, 0), p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-12, -5, 4, 10), const Radius.circular(1.5)), p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8, -5, 4, 10), const Radius.circular(1.5)), p);
    } else if (v == 1) {
      // Stopwatch
      canvas.drawCircle(const Offset(0, 1), 8.5, p);
      canvas.drawLine(const Offset(-3, -10), const Offset(3, -10), p);
      canvas.drawLine(const Offset(0, 1), const Offset(0, -4), p);
      canvas.drawLine(const Offset(0, 1), const Offset(4, 2), p);
    } else if (v == 2) {
      // Pulse wave
      final pulse = Path()
        ..moveTo(-12, 0)
        ..lineTo(-6, 0)
        ..lineTo(-3, -7)
        ..lineTo(1, 7)
        ..lineTo(5, -3)
        ..lineTo(7, 0)
        ..lineTo(12, 0);
      canvas.drawPath(pulse, p);
    } else {
      // Track arc
      canvas.drawOval(const Rect.fromLTWH(-11, -7, 22, 14), p);
      canvas.drawOval(const Rect.fromLTWH(-7, -3.5, 14, 7), p);
    }
  }

  void _drawCafeDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      // Coffee cup + steam
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-8, -2, 14, 11), const Radius.circular(3)), p);
      canvas.drawArc(const Rect.fromLTWH(4, 0, 6, 6), -1.5, 3.1, false, p);
      canvas.drawLine(const Offset(-4, -9), const Offset(-4, -5), p);
      canvas.drawLine(const Offset(0, -10), const Offset(0, -5.5), p);
    } else if (v == 1) {
      // Coffee bean
      canvas.drawOval(const Rect.fromLTWH(-6, -9, 12, 18), p);
      canvas.drawArc(const Rect.fromLTWH(-3, -8, 6, 16), -1.2, 2.4, false, p);
    } else if (v == 2) {
      // Croissant crescent
      final path = Path()
        ..moveTo(-10, 4)
        ..quadraticBezierTo(0, -10, 10, 4)
        ..quadraticBezierTo(0, 0, -10, 4);
      canvas.drawPath(path, p);
    } else {
      // Saucer + steam
      canvas.drawOval(const Rect.fromLTWH(-10, 3, 20, 5), p);
      canvas.drawCircle(const Offset(0, -3), 4.5, p);
    }
  }

  void _drawOutingDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      // Mountains
      final m = Path()
        ..moveTo(-12, 7)
        ..lineTo(-3, -7)
        ..lineTo(3, 2)
        ..lineTo(7, -3)
        ..lineTo(12, 7)
        ..close();
      canvas.drawPath(m, p);
    } else if (v == 1) {
      // Camera
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -5, 20, 13), const Radius.circular(3)), p);
      canvas.drawCircle(const Offset(0, 1.5), 3.6, p);
      canvas.drawLine(const Offset(-4, -5), const Offset(-2, -8), p);
      canvas.drawLine(const Offset(-2, -8), const Offset(2, -8), p);
      canvas.drawLine(const Offset(2, -8), const Offset(4, -5), p);
    } else if (v == 2) {
      // Pine tree
      final t = Path()
        ..moveTo(0, -10)
        ..lineTo(-8, 4)
        ..lineTo(8, 4)
        ..close();
      canvas.drawPath(t, p);
      canvas.drawLine(const Offset(0, 4), const Offset(0, 10), p);
    } else {
      // Map pin
      canvas.drawCircle(const Offset(0, -3), 6, p);
      canvas.drawCircle(const Offset(0, -3), 2, dot);
      canvas.drawLine(const Offset(-4, 1.5), const Offset(0, 9), p);
      canvas.drawLine(const Offset(4, 1.5), const Offset(0, 9), p);
    }
  }

  void _drawMusicDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      // Beamed note
      canvas.drawCircle(const Offset(-5, 6), 3, p);
      canvas.drawCircle(const Offset(5, 4), 3, p);
      canvas.drawLine(const Offset(-2, 6), const Offset(-2, -7), p);
      canvas.drawLine(const Offset(8, 4), const Offset(8, -9), p);
      canvas.drawLine(const Offset(-2, -7), const Offset(8, -9), p);
    } else if (v == 1) {
      // Headphones
      canvas.drawArc(const Rect.fromLTWH(-9, -8, 18, 16), 3.14, 3.14, false, p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-11, 0, 4, 8), const Radius.circular(2)), p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(7, 0, 4, 8), const Radius.circular(2)), p);
    } else if (v == 2) {
      // Microphone
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -9, 8, 12), const Radius.circular(4)), p);
      canvas.drawArc(const Rect.fromLTWH(-7, -3, 14, 10), 0, 3.14, false, p);
      canvas.drawLine(const Offset(0, 7), const Offset(0, 11), p);
    } else {
      // Soundwave
      canvas.drawLine(const Offset(-9, -2), const Offset(-9, 2), p);
      canvas.drawLine(const Offset(-3, -6), const Offset(-3, 6), p);
      canvas.drawLine(const Offset(3, -4), const Offset(3, 4), p);
      canvas.drawLine(const Offset(9, -7), const Offset(9, 7), p);
    }
  }

  void _drawGeneralDoodle(Canvas canvas, int v, Paint p, Paint dot) {
    if (v == 0) {
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -7, 20, 14), const Radius.circular(6)), p);
      canvas.drawLine(const Offset(-5, 0), const Offset(5, 0), p);
    } else if (v == 1) {
      canvas.drawCircle(Offset.zero, 7.5, p);
      canvas.drawCircle(Offset.zero, 2.2, dot);
    } else if (v == 2) {
      final path = Path()
        ..moveTo(0, -8)
        ..lineTo(8, 0)
        ..lineTo(0, 8)
        ..lineTo(-8, 0)
        ..close();
      canvas.drawPath(path, p);
    } else {
      _drawToliiMark(canvas, p);
    }
  }

  @override
  bool shouldRepaint(covariant _CommunityDoodlePainter oldDelegate) {
    return oldDelegate.theme != theme ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.accentStrokeColor != accentStrokeColor ||
        oldDelegate.dotColor != dotColor;
  }
}
