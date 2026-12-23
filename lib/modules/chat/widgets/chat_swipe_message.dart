import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../core/theme/tolii_typography.dart';

/// WhatsApp-style coordinated swipe wrapper for chat messages:
/// - Swipe RIGHT (`dx > 0`) on a message → reveals reply icon + haptic + [onReply]
/// - Swipe LEFT (`dx < 0`) anywhere → notifies parent via [onSharedTimestampDragUpdate]
///   so the **entire conversation column translates together** revealing aligned timestamps.
class ChatSwipeMessage extends StatefulWidget {
  final Widget child;
  final String timestamp;
  final VoidCallback onReply;
  final bool enabled;
  final ValueNotifier<double>? sharedTimestampOffset;
  final ValueChanged<double>? onSharedTimestampDragUpdate;
  final VoidCallback? onSharedTimestampDragEnd;

  const ChatSwipeMessage({
    super.key,
    required this.child,
    required this.timestamp,
    required this.onReply,
    this.enabled = true,
    this.sharedTimestampOffset,
    this.onSharedTimestampDragUpdate,
    this.onSharedTimestampDragEnd,
  });

  @override
  State<ChatSwipeMessage> createState() => _ChatSwipeMessageState();
}

class _ChatSwipeMessageState extends State<ChatSwipeMessage>
    with SingleTickerProviderStateMixin {
  static const double _replyTrigger = 56.0;
  static const double _maxRightDrag = 72.0;
  static const double _maxLeftDrag = 66.0;

  late final AnimationController _resetController;
  double _replyDragOffset = 0.0;
  double _localLeftOffset = 0.0;
  double _resetStartReply = 0.0;
  double _resetStartLeft = 0.0;
  bool _hasTriggeredReplyHaptic = false;
  bool _draggingLeft = false;
  bool _draggingRight = false;

  bool get _useShared =>
      widget.sharedTimestampOffset != null &&
      widget.onSharedTimestampDragUpdate != null &&
      widget.onSharedTimestampDragEnd != null;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_resetController.value);
        setState(() {
          _replyDragOffset = _resetStartReply * (1.0 - t);
          _localLeftOffset = _resetStartLeft * (1.0 - t);
        });
      });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final dx = details.delta.dx;
    if (!_draggingLeft && !_draggingRight) {
      if (dx < 0) {
        _draggingLeft = true;
      } else if (dx > 0) {
        _draggingRight = true;
      }
    }

    if (_draggingLeft) {
      if (_useShared) {
        widget.onSharedTimestampDragUpdate!(dx);
      } else {
        if (_resetController.isAnimating) _resetController.stop();
        setState(() {
          _localLeftOffset = (_localLeftOffset + dx).clamp(-_maxLeftDrag, 0.0);
        });
      }
      return;
    }

    if (_draggingRight) {
      if (_resetController.isAnimating) _resetController.stop();
      final next = (_replyDragOffset + dx).clamp(0.0, _maxRightDrag);
      if (next >= _replyTrigger && !_hasTriggeredReplyHaptic) {
        _hasTriggeredReplyHaptic = true;
        HapticFeedback.lightImpact();
      } else if (next < _replyTrigger && _hasTriggeredReplyHaptic) {
        _hasTriggeredReplyHaptic = false;
      }
      setState(() => _replyDragOffset = next);
    }
  }

  void _onDragEnd() {
    if (!widget.enabled) return;
    if (_draggingLeft) {
      _draggingLeft = false;
      if (_useShared) {
        widget.onSharedTimestampDragEnd!();
      } else {
        _resetStartReply = _replyDragOffset;
        _resetStartLeft = _localLeftOffset;
        if (_resetStartLeft.abs() > 0.5) {
          _resetController.forward(from: 0.0);
        } else {
          setState(() => _localLeftOffset = 0.0);
        }
      }
      return;
    }

    if (_draggingRight) {
      _draggingRight = false;
      if (_replyDragOffset >= _replyTrigger) {
        widget.onReply();
      }
      _hasTriggeredReplyHaptic = false;
      _resetStartReply = _replyDragOffset;
      _resetStartLeft = _localLeftOffset;
      if (_resetStartReply.abs() > 0.5) {
        _resetController.forward(from: 0.0);
      } else {
        setState(() => _replyDragOffset = 0.0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final double replyProgress = (_replyDragOffset / _replyTrigger).clamp(0.0, 1.0);

    Widget buildContent(double sharedLeftOffset, Widget bubbleChild) {
      final double totalDx = _replyDragOffset + sharedLeftOffset;
      final double timeProgress = (-sharedLeftOffset / 44.0).clamp(0.0, 1.0);

      return Stack(
        alignment: Alignment.center,
        children: [
          if (_replyDragOffset > 2)
            Positioned(
              left: 10,
              child: Opacity(
                opacity: replyProgress,
                child: Transform.scale(
                  scale: 0.72 + 0.28 * replyProgress,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: replyProgress >= 1.0
                          ? ToliiColors.lightPrimary
                          : Colors.white.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      size: 16,
                      color: replyProgress >= 1.0
                          ? Colors.white
                          : ToliiColors.lightPrimary,
                    ),
                  ),
                ),
              ),
            ),
          if (sharedLeftOffset < -2)
            Positioned(
              right: 2,
              child: Opacity(
                opacity: timeProgress,
                child: Text(
                  widget.timestamp,
                  style: ToliiTypography.metadata.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(totalDx, 0),
            child: bubbleChild,
          ),
        ],
      );
    }

    final inner = _useShared
        ? ValueListenableBuilder<double>(
            valueListenable: widget.sharedTimestampOffset!,
            child: widget.child,
            builder: (context, sharedOffset, child) =>
                buildContent(sharedOffset, child!),
          )
        : buildContent(_localLeftOffset, widget.child);

    if (!widget.enabled) {
      return inner;
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: (_) => _onDragEnd(),
      onHorizontalDragCancel: _onDragEnd,
      child: inner,
    );
  }
}
