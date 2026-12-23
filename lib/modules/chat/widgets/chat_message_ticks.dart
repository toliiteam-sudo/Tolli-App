import 'package:flutter/material.dart';
import '../models/chat_module_models.dart';

/// WhatsApp-style animated sending / sent / delivered (grey) / read (blue) indicator.
class ChatMessageTicks extends StatelessWidget {
  final ChatMessageDeliveryStatus status;
  final bool onDarkBubble;

  const ChatMessageTicks({
    super.key,
    required this.status,
    this.onDarkBubble = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color neutralColor = onDarkBubble
        ? Colors.white.withValues(alpha: 0.72)
        : const Color(0xFF94A3B8);
    final Color readColor = onDarkBubble
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0EA5E9);

    final Widget icon;
    switch (status) {
      case ChatMessageDeliveryStatus.sending:
        icon = Icon(
          Icons.schedule_rounded,
          key: const ValueKey('tick_sending'),
          size: 13.5,
          color: neutralColor,
        );
        break;
      case ChatMessageDeliveryStatus.sent:
        icon = Icon(
          Icons.done_rounded,
          key: const ValueKey('tick_sent'),
          size: 15,
          color: neutralColor,
        );
        break;
      case ChatMessageDeliveryStatus.delivered:
        icon = Icon(
          Icons.done_all_rounded,
          key: const ValueKey('tick_delivered'),
          size: 15,
          color: neutralColor,
        );
        break;
      case ChatMessageDeliveryStatus.read:
        icon = Icon(
          Icons.done_all_rounded,
          key: const ValueKey('tick_read'),
          size: 15,
          color: readColor,
        );
        break;
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.75, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: icon,
    );
  }
}
