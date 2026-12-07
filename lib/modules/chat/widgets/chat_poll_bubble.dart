import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../models/chat_module_models.dart';

/// Interactive WhatsApp-style voting bar message bubble.
class ChatPollBubble extends StatelessWidget {
  final ChatPollData poll;
  final String currentUid;
  final bool isMe;
  final ValueChanged<String> onVoteOption;

  const ChatPollBubble({
    super.key,
    required this.poll,
    required this.currentUid,
    required this.isMe,
    required this.onVoteOption,
  });

  @override
  Widget build(BuildContext context) {
    final totalVoters = poll.totalVoters;
    final bgColor = isMe ? AppColors.primary : Colors.white;
    final titleColor = isMe ? Colors.white : const Color(0xFF0F172A);
    final subColor = isMe ? Colors.white.withValues(alpha: 0.8) : const Color(0xFF64748B);

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.78,
      ),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(isMe ? 16 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 16),
        ),
        border: isMe ? null : Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.poll_rounded,
                size: 16,
                color: isMe ? Colors.white : AppColors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                poll.allowMultiple ? 'POLL · SELECT MULTIPLE' : 'POLL',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: subColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            poll.question,
            style: AppTypography.titleMedium.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 12),
          ...poll.options.map((opt) {
            final optVotes = poll.votesForOption(opt.id);
            final ratio = totalVoters > 0 ? (optVotes / totalVoters).clamp(0.0, 1.0) : 0.0;
            final pct = (ratio * 100).round();
            final votedByMe = currentUid.isNotEmpty && poll.hasVoted(currentUid, opt.id);

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onVoteOption(opt.id);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: isMe
                        ? Colors.white.withValues(alpha: votedByMe ? 0.22 : 0.12)
                        : (votedByMe ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC)),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: votedByMe
                          ? (isMe ? Colors.white : AppColors.primary)
                          : (isMe ? Colors.white.withValues(alpha: 0.24) : const Color(0xFFE2E8F0)),
                      width: votedByMe ? 1.4 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            votedByMe ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                            size: 16,
                            color: votedByMe
                                ? (isMe ? Colors.white : AppColors.primary)
                                : subColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              opt.text,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: votedByMe ? FontWeight.w700 : FontWeight.w600,
                                color: titleColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$optVotes ($pct%)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: subColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 5,
                          backgroundColor: isMe
                              ? Colors.white.withValues(alpha: 0.16)
                              : const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isMe ? Colors.white : AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 2),
          Text(
            '$totalVoters ${totalVoters == 1 ? 'vote' : 'votes'}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: subColor,
            ),
          ),
        ],
      ),
    );
  }
}
