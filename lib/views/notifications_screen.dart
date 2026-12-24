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
import '../widgets/toli_confirmation_dialog.dart';
import '../widgets/toli_empty_state.dart';
import '../widgets/toli_refresh_indicator.dart';
import 'activity_detail_screen.dart';
import 'community_chat_screen.dart';
import '../core/theme/tolii_colors.dart';

enum NotificationFilter { all, unread, activities, chats }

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
  NotificationFilter _selectedFilter = NotificationFilter.all;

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

  void _confirmClearAll(BuildContext context) {
    HapticFeedback.mediumImpact();
    ToliConfirmationDialog.show(
      context,
      icon: Icons.delete_sweep_rounded,
      title: 'Clear All Notifications?',
      message:
          'This will clear all notifications from your inbox. You can still view activities and chats directly.',
      confirmText: 'Clear All',
      isDestructive: true,
      onConfirm: () async {
        await NotificationController.instance.clearAllNotifications();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('All notifications cleared.'),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      },
    );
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
      } else {
        // Stale request lacking activity/sender metadata -> clean up
        success = true;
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
              : (success ? const Color(0xFF0F172A) : const Color(0xFFDC2626)),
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
      final cleanTitle =
          rawTitle.replaceAll(RegExp(r'\s*\(\d+ new messages\)$'), '');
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

  String _getCategoryLabel(NotificationModel item) {
    switch (item.type) {
      case NotificationTypes.joinRequest:
        return 'Join Request';
      case NotificationTypes.requestAccepted:
        return 'Approved';
      case NotificationTypes.requestRejected:
        return 'Declined';
      case NotificationTypes.activityUpdated:
        return 'Activity Update';
      case NotificationTypes.activityCancelled:
        return 'Cancelled';
      case NotificationTypes.chatMessage:
        return 'Activity Chat';
      case NotificationTypes.communityChat:
        return 'Community';
      default:
        return 'Alert';
    }
  }

  List<NotificationModel> _applyFilter(List<NotificationModel> all) {
    switch (_selectedFilter) {
      case NotificationFilter.unread:
        return all.where((n) => !n.isRead).toList();
      case NotificationFilter.activities:
        return all.where((n) => !n.isChatNotification).toList();
      case NotificationFilter.chats:
        return all.where((n) => n.isChatNotification).toList();
      case NotificationFilter.all:
        return all;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationController.instance,
      builder: (context, _) {
        final controller = NotificationController.instance;
        final allNotifications = controller.notifications;
        final filtered = _applyFilter(allNotifications);
        final hasUnread = controller.hasUnread;

        return Scaffold(
          backgroundColor: context.toliiBg,
          body: SafeArea(
            child: Column(
              children: [
                // 1. Sleek Top Navigation Header
                Container(
                  color: context.toliiSurface,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: context.toliiBg,
                            shape: BoxShape.circle,
                            border: Border.all(color: context.toliiBorder),
                          ),
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 16,
                            color: context.toliiTextPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Notifications',
                                  style: AppTypography.headline.copyWith(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: context.toliiTextPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                if (controller.unreadCount > 0) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${controller.unreadCount} new',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (allNotifications.isNotEmpty)
                              Text(
                                'Swipe left on any item to dismiss',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 11.5,
                                  color: const Color(0xFF94A3B8),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (hasUnread) ...[
                        GestureDetector(
                          onTap: () => _markAllAsRead(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: context.toliiElevated,
                              borderRadius: BorderRadius.circular(10),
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
                        ),
                      ],
                      if (allNotifications.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => _confirmClearAll(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFFECACA)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.delete_sweep_rounded,
                                  size: 15,
                                  color: Color(0xFFDC2626),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Clear all',
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFDC2626),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // 2. Category Filter Bar
                if (allNotifications.isNotEmpty)
                  Container(
                    color: context.toliiSurface,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildFilterPill(
                            filter: NotificationFilter.all,
                            label: 'All',
                            count: allNotifications.length,
                          ),
                          const SizedBox(width: 8),
                          _buildFilterPill(
                            filter: NotificationFilter.unread,
                            label: 'Unread',
                            count: controller.unreadCount,
                          ),
                          const SizedBox(width: 8),
                          _buildFilterPill(
                            filter: NotificationFilter.activities,
                            label: 'Activities',
                            count: allNotifications.where((n) => !n.isChatNotification).length,
                          ),
                          const SizedBox(width: 8),
                          _buildFilterPill(
                            filter: NotificationFilter.chats,
                            label: 'Chats',
                            count: allNotifications.where((n) => n.isChatNotification).length,
                          ),
                        ],
                      ),
                    ),
                  ),

                Divider(color: context.toliiDivider, height: 1),

                // 3. Body (Loading / Error / Empty / List)
                Expanded(
                  child: _buildBody(context, controller, allNotifications, filtered),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterPill({
    required NotificationFilter filter,
    required String label,
    required int count,
  }) {
    final isSelected = _selectedFilter == filter;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedFilter = filter);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTypography.caption.copyWith(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF475569),
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.22)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : const Color(0xFF334155),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    NotificationController controller,
    List<NotificationModel> allNotifications,
    List<NotificationModel> filtered,
  ) {
    if (controller.isLoading && allNotifications.isEmpty) {
      return Center(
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
                color: context.toliiTextSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (controller.errorMessage != null && allNotifications.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.toliiBorder),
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
                    color: context.toliiTextPrimary,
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
      child: filtered.isEmpty
          ? SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ToliEmptyState(
                  title: allNotifications.isEmpty
                      ? 'No notifications yet'
                      : 'Nothing in this filter',
                  subtitle: allNotifications.isEmpty
                      ? "You're all caught up! Updates about activities, join requests, and chats will appear here."
                      : 'Switch tabs above to view your other notifications.',
                  mainIcon: Icons.notifications_none_rounded,
                ),
              ),
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: filtered.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final item = filtered[idx];
                return Dismissible(
                  key: ValueKey('dismiss_${item.id}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Clear',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                  onDismissed: (_) {
                    HapticFeedback.lightImpact();
                    NotificationController.instance.deleteNotificationById(item.id);
                  },
                  child: _buildNotificationCard(context, item),
                );
              },
            ),
    );
  }

  Widget _buildNotificationCard(BuildContext context, NotificationModel item) {
    final isUnread = !item.isRead;
    final isJoinRequest = item.type == NotificationTypes.joinRequest;
    final status = item.requestStatus ?? 'PENDING';
    final isProcessing = _processingIds.contains(item.id);
    final accentColor = _getIconColor(item.type);

    return GestureDetector(
      onTap: () => _onNotificationTap(context, item),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isUnread ? Colors.white : const Color(0xFFFDFEFE),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isUnread ? const Color(0xFFBFD3FA) : const Color(0xFFE2E8F0),
            width: isUnread ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isUnread
                  ? AppColors.primary.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.015),
              blurRadius: isUnread ? 12 : 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            children: [
              if (isUnread)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 4,
                    color: AppColors.primary,
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(isUnread ? 16 : 14, 14, 14, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Leading Avatar with mini type badge overlay
                    _buildLeadingAvatar(item),
                    const SizedBox(width: 13),

                    // Main Content
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _getIconBgColor(item.type),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _getCategoryLabel(item),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: accentColor,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                _formatTime(item.createdAt),
                                style: AppTypography.caption.copyWith(
                                  fontSize: 11.5,
                                  color: isUnread
                                      ? AppColors.primary
                                      : const Color(0xFF94A3B8),
                                  fontWeight:
                                      isUnread ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                              if (isUnread) ...[
                                const SizedBox(width: 6),
                                Container(
                                  key: ValueKey('unread_dot_${item.id}'),
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.title,
                            style: AppTypography.titleMedium.copyWith(
                              fontSize: 14.5,
                              fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600,
                              color: context.toliiTextPrimary,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.body,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(
                              fontSize: 12.8,
                              height: 1.38,
                              color: isUnread
                                  ? const Color(0xFF334155)
                                  : const Color(0xFF64748B),
                            ),
                          ),

                          // Inline Action Buttons for Join Requests
                          if (isJoinRequest && status == 'PENDING') ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _respondToRequest(
                                      context,
                                      item,
                                      accept: true,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isProcessing
                                            ? AppColors.primary.withValues(alpha: 0.65)
                                            : AppColors.primary,
                                        borderRadius: BorderRadius.circular(11),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.primary
                                                .withValues(alpha: 0.22),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      alignment: Alignment.center,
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
                                            const Icon(
                                              Icons.check_rounded,
                                              size: 15,
                                              color: Colors.white,
                                            ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Approve',
                                            style: AppTypography.buttonText.copyWith(
                                              fontSize: 12.8,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _respondToRequest(
                                      context,
                                      item,
                                      accept: false,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.toliiSurface,
                                        borderRadius: BorderRadius.circular(11),
                                        border: Border.all(
                                          color: const Color(0xFFCBD5E1),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        'Decline',
                                        style: AppTypography.buttonText.copyWith(
                                          fontSize: 12.8,
                                          fontWeight: FontWeight.w700,
                                          color: context.toliiTextSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeadingAvatar(NotificationModel item) {
    final photo = item.senderPhotoUrl;
    if (photo != null && photo.isNotEmpty && photo.startsWith('http')) {
      return SizedBox(
        width: 46,
        height: 46,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                photo,
                width: 46,
                height: 46,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _buildTypeIconBox(item.type),
              ),
            ),
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: _getIconColor(item.type),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Icon(
                  _getIconForType(item.type),
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return _buildTypeIconBox(item.type);
  }

  Widget _buildTypeIconBox(String type) {
    return Container(
      width: 46,
      height: 46,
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
