import 'package:flutter/material.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../core/theme/tolii_typography.dart';

/// Subtle animated three-dot typing indicator inspired by Apple Messages.
class ChatTypingIndicator extends StatefulWidget {
  final String label;

  const ChatTypingIndicator({
    super.key,
    required this.label,
  });

  @override
  State<ChatTypingIndicator> createState() => _ChatTypingIndicatorState();
}

class _ChatTypingIndicatorState extends State<ChatTypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: ToliiColors.lightBorder),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(3, (index) {
                        final phase = (_controller.value + index * 0.2) % 1.0;
                        final bounce = phase < 0.5
                            ? phase * 2
                            : (1.0 - phase) * 2;
                        return Padding(
                          padding: EdgeInsets.only(right: index < 2 ? 4 : 0),
                          child: Transform.translate(
                            offset: Offset(0, -3.0 * bounce),
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: Color.lerp(
                                  const Color(0xFFCBD5E1),
                                  ToliiColors.lightPrimary,
                                  bounce,
                                ),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
                if (widget.label.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    widget.label,
                    style: ToliiTypography.metadata.copyWith(
                      color: ToliiColors.lightTextSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
