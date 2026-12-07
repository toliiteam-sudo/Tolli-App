import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../controllers/activities_controller.dart';
import '../controllers/notification_controller.dart';
import '../models/activity_model.dart';
import '../models/activity_request_model.dart';
import '../models/notification_model.dart';
import '../modules/chat/presenters/chat_hub_presenter.dart';
import '../repositories/activity_repository.dart';
import '../utils/app_transitions.dart';
import '../widgets/toli_empty_state.dart';
import '../widgets/toli_refresh_indicator.dart';
import 'activity_detail_screen.dart';
import 'community_chat_screen.dart';

class NotificationItemModel {
  final String id;
  final String title;
  final String body;
  final String time;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;
  final bool isUnread;
  final String? activityId;
  final bool isJoinRequest;
  final String? requestStatus; // 'PENDING', 'APPROVED', 'DECLINED'
  final String? requesterName;

  const NotificationItemModel({
    required this.id,
    required this.title,
    required this.body,
    required this.time,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
    this.isUnread = true,
    this.activityId,
    this.isJoinRequest = false,
    this.requestStatus,
    this.requesterName,
  });

  NotificationItemModel copyWith({
    bool? isUnread,
    String? requestStatus,
  }) {
    return NotificationItemModel(
      id: id,
      title: title,
      body: body,
      time: time,
      icon: icon,
      iconColor: iconColor,
      iconBgColor: iconBgColor,
      isUnread: isUnread ?? this.isUnread,
      activityId: activityId,
      isJoinRequest: isJoinRequest,
      requestStatus: requestStatus ?? this.requestStatus,
      requesterName: requesterName,
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  final Future<bool> Function(NotificationModel item, bool accept)?
      onRespondJoinRequest;
  final Future<ActivityModel?> Function(String activityId)? onFetchActivity;

  const NotificationsScreen({
    super.key,
    this.onRespondJoinRequest,
    this.onFetchActivity,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final Set<String> _processingIds = <String>{};

  void _markAllAsRead(BuildContext context) async {
    HapticFeedback.lightImpact();
    await NotificationController.instance.markAllAsRead();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('All notifications marked as read.'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _respondToRequest(
    BuildContext context,
    NotificationModel item, {
    required bool accept,
  }) async {
    if (_processingIds.contains(item.id)) return;
    HapticFeedback.lightImpact();

    setState(() => _processingIds.add(item.id));
    bool success = false;
    try {
      if (widget.onRespondJoinRequest != null) {
        success = await widget.onRespondJoinRequest!(item, accept);
      } else if (item.relatedActivityId != null && item.senderId != null) {
        success = await ActivityRepository().respondToJoinRequest(
          activityId: item.relatedActivityId!,
          request: ActivityRequestModel(
            uid: item.senderId!,
            activityId: item.relatedActivityId!,
            userName: item.senderName ?? 'Player',
            userUsername: '',
            userPhotoUrl: item.senderPhotoUrl,
          ),
          accept: accept,
        );
      }

      if (success) {
        await NotificationController.instance.removeJoinRequestNotification(
          notificationId: item.id,
          activityId: item.relatedActivityId,
          senderId: item.senderId,
        );
      }
    } catch (e) {
      debugPrint('Error handling join request notification: $e');
      success = false;
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(item.id));
      }
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accept
                ? (success
                    ? 'Approved ${item.senderName ?? 'player'}\'s request!'
                    : 'Unable to approve ${item.senderName ?? 'player'}. The activity may already be full.')
                : (success
                    ? 'Declined ${item.senderName ?? 'player'}\'s request'
                    : 'Unable to decline request. Please try again.'),
          ),
          backgroundColor: accept
              ? (success ? AppColors.primary : const Color(0xFFDC2626))
              : (success ? null : const Color(0xFFDC2626)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _onNotificationTap(
    BuildContext context,
    NotificationModel item,
  ) async {
    HapticFeedback.lightImpact();
    await NotificationController.instance.markAsRead(item.id);
    if (!context.mounted) return;

    // 1. Deep-navigate straight to CommunityChatScreen for chat notifications
    if (item.isChatNotification) {
      final roomId = item.effectiveChatRoomId ?? '';
      if (roomId.isEmpty) return;

      await NotificationController.instance.markRoomNotificationsAsRead(
        roomId,
        isActivityGroup: item.isActivityGroup,
      );
      if (!context.mounted) return;

      final catalogItem = ChatHubPresenter.discoverAndLocalCatalog[roomId];
      final rawTitle = (item.chatRoomTitle != null && item.chatRoomTitle!.isNotEmpty)
          ? item.chatRoomTitle!
          : (catalogItem?.title ??
              (item.isActivityGroup ? 'Activity Chat' : item.title));
      final cleanTitle = rawTitle.replaceAll(RegExp(r'\s*\(\d+ new messages\)$'), '');
      final initials = cleanTitle.trim().isNotEmpty
          ? cleanTitle
              .trim()
              .substring(0, cleanTitle.trim().length >= 2 ? 2 : 1)
              .toUpperCase()
          : (item.isActivityGroup ? 'AC' : 'CM');

      ActivityModel? linkedActivity;
      if (item.isActivityGroup) {
        final actCtrl = ActivitiesController();
        final cached = [...actCtrl.userActivities, ...actCtrl.activities]
            .where((a) => a.id == roomId)
            .toList();
        if (cached.isNotEmpty) {
          linkedActivity = cached.first;
        }
      }

      Navigator.of(context).push(
        AppTransitions.slidePageRoute(
          CommunityChatScreen(
            communityId: roomId,
            title: cleanTitle,
            membersCount: catalogItem?.membersCount ??
                (item.isActivityGroup ? 'Activity Group' : 'Community'),
            avatarInitials: catalogItem?.avatarInitials ?? initials,
            isActivityGroup: item.isActivityGroup,
            initialActivity: linkedActivity,
          ),
        ),
      );
      return;
    }

    // 2. Deep-navigate to ActivityDetailScreen for activity notifications
    final activityId = item.relatedActivityId;
    if (activityId != null && activityId.isNotEmpty) {
      final controller = ActivitiesController();
      final all = [...controller.userActivities, ...controller.activities];
      final matches = all.where((a) => a.id == activityId).toList();

      ActivityModel? targetActivity = matches.isNotEmpty ? matches.first : null;
      if (targetActivity == null) {
        if (widget.onFetchActivity != null) {
          targetActivity = await widget.onFetchActivity!(activityId);
        } else {
          targetActivity = await ActivityRepository().getActivityById(activityId);
        }
      }

      if (!context.mounted) return;
      if (targetActivity != null) {
        Navigator.of(context).push(
          AppTransitions.slidePageRoute(
            ActivityDetailScreen(activity: targetActivity),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              item.type == NotificationTypes.activityCancelled
                  ? 'This activity was cancelled by the host.'
                  : 'This activity is no longer available.',
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  String _formatTime(DateTime? date) {
    if (date == null) return '';
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${date.day}/${date.month}';
  }

  IconData _getIconForType(String type) {
    switch (type) {
      case NotificationTypes.joinRequest:
        return Icons.person_add_rounded;
      case NotificationTypes.requestAccepted:
        return Icons.check_circle_rounded;
      case NotificationTypes.requestRejected:
        return Icons.cancel_rounded;
      case NotificationTypes.activityUpdated:
        return Icons.edit_calendar_rounded;
      case NotificationTypes.activityCancelled:
        return Icons.event_busy_rounded;
      case NotificationTypes.newActivity:
        return Icons.sports_cricket_rounded;
      case NotificationTypes.chatMessage:
        return Icons.forum_rounded;
      case NotificationTypes.communityChat:
        return Icons.groups_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _getIconColor(String type) {
    switch (type) {
      case NotificationTypes.joinRequest:
        return const Color(0xFF0284C7);
      case NotificationTypes.requestAccepted:
        return const Color(0xFF16A34A);
      case NotificationTypes.requestRejected:
      case NotificationTypes.activityCancelled:
        return const Color(0xFFDC2626);
      case NotificationTypes.activityUpdated:
        return const Color(0xFF2563EB);
      case NotificationTypes.newActivity:
        return const Color(0xFFD97706);
      case NotificationTypes.chatMessage:
        return AppColors.primary;
      case NotificationTypes.communityChat:
        return const Color(0xFF7C3AED);
      default:
        return AppColors.primary;
    }
  }

  Color _getIconBgColor(String type) {
    switch (type) {
      case NotificationTypes.joinRequest:
        return const Color(0xFFE0F2FE);
      case NotificationTypes.requestAccepted:
        return const Color(0xFFDCFCE7);
      case NotificationTypes.requestRejected:
      case NotificationTypes.activityCancelled:
        return const Color(0xFFFEE2E2);
      case NotificationTypes.activityUpdated:
        return const Color(0xFFDBEAFE);
      case NotificationTypes.newActivity:
        return const Color(0xFFFEF3C7);
      case NotificationTypes.chatMessage:
        return const Color(0xFFE0E7FF);
      case NotificationTypes.communityChat:
        return const Color(0xFFF3E8FF);
      default:
        return const Color(0xFFEEF4FF);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationController.instance,
      builder: (context, _) {
        final controller = NotificationController.instance;
        final notifications = controller.notifications;
        final hasUnread = controller.hasUnread;

        return Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          body: SafeArea(
            child: Column(
              children: [
                // Top Nav Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 16,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Notifications',
                          style: AppTypography.headline.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (hasUnread)
                        GestureDetector(
                          onTap: () => _markAllAsRead(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF4FF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Read all',
                              style: AppTypography.caption.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 38),
                    ],
                  ),
                ),
                const Divider(color: Color(0xFFF1F5F9), height: 1),

                // Body (Loading / Error / Empty / List)
                Expanded(
                  child: _buildBody(context, controller, notifications),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    NotificationController controller,
    List<NotificationModel> notifications,
  ) {
    if (controller.isLoading && notifications.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.primary),
            SizedBox(height: 12),
            Text(
              'Loading notifications...',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    if (controller.errorMessage != null && notifications.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFEE2E2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.error_outline_rounded,
                    color: Color(0xFFDC2626),
                    size: 28,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  controller.errorMessage!,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySubtitle.copyWith(
                    fontSize: 14,
                    color: const Color(0xFF334155),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: controller.retry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ToliRefreshIndicator(
      onRefresh: () async {
        controller.retry();
        await Future.delayed(const Duration(milliseconds: 400));
      },
      child: notifications.isEmpty
          ? SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              child: const Padding(
                padding: EdgeInsets.all(24),
                child: ToliEmptyState(
                  title: 'No notifications yet',
                  subtitle:
                      "You're all caught up! Updates about activities, join requests, and chats will appear here.",
                  mainIcon: Icons.notifications_none_rounded,
                ),
              ),
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              itemCount: notifications.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 12),
              itemBuilder: (ctx, idx) {
                final item = notifications[idx];
                return _buildNotificationCard(context, item);
              },
            ),
    );
  }

  Widget _buildNotificationCard(BuildContext context, NotificationModel item) {
    final isUnread = !item.isRead;
    final isJoinRequest = item.type == NotificationTypes.joinRequest;
    final status = item.requestStatus ?? 'PENDING';
    final isProcessing = _processingIds.contains(item.id);

    return GestureDetector(
      onTap: () => _onNotificationTap(context, item),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUnread ? Colors.white : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isUnread ? const Color(0xFFBDD0F8) : const Color(0xFFE2E8F0),
            width: isUnread ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isUnread ? 0.04 : 0.01),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Leading Icon / Avatar
            _buildLeadingAvatar(item),
            const SizedBox(width: 14),

            // Text Content & Action Buttons
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: AppTypography.titleMedium.copyWith(
                            fontSize: 14.5,
                            fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatTime(item.createdAt),
                        style: AppTypography.caption.copyWith(
                          fontSize: 11.5,
                          color: isUnread ? AppColors.primary : const Color(0xFF94A3B8),
                          fontWeight: isUnread ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.body,
                    style: AppTypography.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.35,
                      color: const Color(0xFF475569),
                    ),
                  ),

                  // Inline Action Buttons for Join Requests
                  if (isJoinRequest) ...[
                    if (status == 'PENDING') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _respondToRequest(context, item, accept: true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                              decoration: BoxDecoration(
                                color: isProcessing
                                    ? AppColors.primary.withValues(alpha: 0.65)
                                    : AppColors.primary,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(alpha: 0.25),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isProcessing)
                                    const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  else
                                    const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Approve',
                                    style: AppTypography.buttonText.copyWith(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _respondToRequest(context, item, accept: false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                'Decline',
                                style: AppTypography.buttonText.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else if (status == 'APPROVED') ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF16A34A)),
                            const SizedBox(width: 4),
                            Text(
                              'Approved',
                              style: AppTypography.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF16A34A),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (status == 'DECLINED') ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cancel_rounded, size: 14, color: Color(0xFF64748B)),
                            const SizedBox(width: 4),
                            Text(
                              'Declined',
                              style: AppTypography.caption.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),

            // Unread Blue Dot
            if (isUnread) ...[
              const SizedBox(width: 10),
              Container(
                key: ValueKey('unread_dot_${item.id}'),
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 4),
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLeadingAvatar(NotificationModel item) {
    final photo = item.senderPhotoUrl;
    if (photo != null && photo.isNotEmpty && photo.startsWith('http')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          photo,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildTypeIconBox(item.type),
        ),
      );
    }
    return _buildTypeIconBox(item.type);
  }

  Widget _buildTypeIconBox(String type) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: _getIconBgColor(type),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Icon(
        _getIconForType(type),
        color: _getIconColor(type),
        size: 22,
      ),
    );
  }
}
