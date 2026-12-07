import 'package:flutter/material.dart';
import '../models/chat_module_models.dart';

/// WhatsApp-style sent / delivered (grey) / read (blue) tick indicator.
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

    switch (status) {
      case ChatMessageDeliveryStatus.sent:
        return Icon(Icons.done_rounded, size: 15, color: neutralColor);
      case ChatMessageDeliveryStatus.delivered:
        return Icon(Icons.done_all_rounded, size: 15, color: neutralColor);
      case ChatMessageDeliveryStatus.read:
        return Icon(Icons.done_all_rounded, size: 15, color: readColor);
    }
  }
}
