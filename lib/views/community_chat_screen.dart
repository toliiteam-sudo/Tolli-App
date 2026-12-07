import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../models/activity_model.dart';
import '../modules/chat/models/chat_module_models.dart';
import '../modules/chat/presenters/chat_room_presenter.dart';
import '../modules/chat/views/activity_group_detail_screen.dart';
import '../modules/chat/views/chat_location_picker_screen.dart';
import '../modules/chat/widgets/chat_attachment_sheet.dart';
import '../modules/chat/widgets/chat_location_bubble.dart';
import '../modules/chat/widgets/chat_media_bubble.dart';
import '../modules/chat/widgets/chat_message_ticks.dart';
import '../modules/chat/widgets/chat_poll_bubble.dart';
import '../modules/chat/widgets/chat_system_pill.dart';
import '../modules/chat/widgets/create_poll_sheet.dart';
import '../services/deep_link_service.dart';
import '../services/toli_share_service.dart';
import '../widgets/toli_confirmation_dialog.dart';

class CommunityChatScreen extends StatefulWidget {
  final String communityId;
  final String title;
  final String membersCount;
  final String avatarInitials;
  final bool isActivityGroup;
  final bool isInactive;
  final ActivityModel? initialActivity;
  final VoidCallback? onLeaveGroup;

  const CommunityChatScreen({
    super.key,
    this.communityId = 'global',
    this.title = 'Football Match',
    this.membersCount = '8 members',
    this.avatarInitials = 'FT',
    this.isActivityGroup = false,
    this.isInactive = false,
    this.initialActivity,
    this.onLeaveGroup,
  });

  @override
  State<CommunityChatScreen> createState() => _CommunityChatScreenState();
}

class _CommunityChatScreenState extends State<CommunityChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final ChatRoomPresenter _presenter;
  bool _isAttachmentMenuOpen = false;
  int _lastMsgCount = 0;
  bool _hasDoneInitialScroll = false;
  bool _isAtBottom = true;
  int _unreadNewMessagesCount = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScrollChanged);
    _presenter = ChatRoomPresenter(
      roomId: widget.communityId,
      isActivityGroup: widget.isActivityGroup,
      roomTitle: widget.title,
      initialActivity: widget.initialActivity,
    )..init();
    _presenter.addListener(_onPresenterUpdated);
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.offset;
    final nearBottom = (maxScroll - currentScroll) <= 120;
    if (nearBottom != _isAtBottom || (nearBottom && _unreadNewMessagesCount > 0)) {
      setState(() {
        _isAtBottom = nearBottom;
        if (nearBottom) {
          _unreadNewMessagesCount = 0;
        }
      });
    }
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (animated) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(target);
      }
      if (mounted && (_unreadNewMessagesCount > 0 || !_isAtBottom)) {
        setState(() {
          _isAtBottom = true;
          _unreadNewMessagesCount = 0;
        });
      }
    });
  }

  void _onPresenterUpdated() {
    final msgs = _presenter.messages;
    final nextCount = msgs.length;

    if (!_hasDoneInitialScroll && nextCount > 0) {
      _hasDoneInitialScroll = true;
      _lastMsgCount = nextCount;
      _scrollToBottom(animated: false);
      return;
    }

    if (nextCount > _lastMsgCount) {
      final delta = nextCount - _lastMsgCount;
      final newMsgs = msgs.sublist(_lastMsgCount);
      _lastMsgCount = nextCount;

      final sentByMe = newMsgs.any((m) => m.isMe);
      if (sentByMe || _isAtBottom) {
        _scrollToBottom(animated: true);
      } else {
        final incomingCount = newMsgs.where((m) => !m.isMe && !m.isSystem).length;
        setState(() {
          _unreadNewMessagesCount += incomingCount > 0 ? incomingCount : delta;
        });
      }
    } else {
      _lastMsgCount = nextCount;
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScrollChanged);
    _presenter.removeListener(_onPresenterUpdated);
    _presenter.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    _messageController.clear();
    await _presenter.sendText(text);
    _scrollToBottom(animated: true);
  }

  Future<void> _pickImage(ImageSource source) async {
    final err = await _presenter.pickAndSendImage(source);
    if (err == null) _scrollToBottom(animated: true);
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _pickVideo() async {
    final err = await _presenter.pickAndSendVideo();
    if (err == null) _scrollToBottom(animated: true);
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _openPollComposer() async {
    final draft = await CreatePollSheet.show(context);
    if (draft == null) return;
    final ok = await _presenter.createPoll(
      question: draft.question,
      options: draft.options,
      allowMultiple: draft.allowMultiple,
    );
    if (ok) _scrollToBottom(animated: true);
  }

  Future<void> _openLocationPicker() async {
    final act = _presenter.activity;
    LatLng? initial;
    if (act?.latitude != null && act?.longitude != null) {
      initial = LatLng(act!.latitude!, act.longitude!);
    }
    final picked = await ChatLocationPickerScreen.pickLocation(
      context,
      initialCenter: initial,
      defaultLabel: 'Current Location',
    );
    if (picked != null) {
      final ok = await _presenter.sendLocation(picked);
      if (ok) _scrollToBottom(animated: true);
    }
  }

  /// Opens WhatsApp-style Activity Group Info when tapping header DP/Title.
  void _openGroupDetail() {
    if (!widget.isActivityGroup) return;
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ActivityGroupDetailScreen(
          activityId: widget.communityId,
          fallbackTitle: widget.title,
          avatarInitials: widget.avatarInitials,
          initialActivity: _presenter.activity,
          initialParticipants: _presenter.participants,
          onLeaveGroup: widget.onLeaveGroup,
        ),
      ),
    );
  }

  /// Single regular system share dialog only (no custom multi-option popup).
  void _shareSingleSystemLink() {
    HapticFeedback.lightImpact();
    if (widget.isActivityGroup) {
      final act = _presenter.activity ??
          ActivityModel(
            id: widget.communityId,
            title: widget.title.replaceFirst(' Chat', ''),
            subtitle: 'Upcoming',
            iconAsset: '',
            skillLevel: SkillLevel.allLevels,
            joinedPlayers: 1,
            totalPlayers: 8,
            pricePerPerson: 0,
          );
      ToliShareService.shareActivity(context, act);
      return;
    }

    ToliShareService.shareCommunity(
      context,
      name: widget.title,
      description: 'Join ${widget.title} on TOLII!',
      handle: widget.avatarInitials.toLowerCase(),
    );
  }

  void _showCommunityOptionsMenu() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(ctx).padding.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              widget.title,
              style: AppTypography.headline.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.membersCount,
              style: AppTypography.caption.copyWith(
                fontSize: 13,
                color: const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 16),
            if (widget.onLeaveGroup != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.exit_to_app_rounded, color: Color(0xFFDC2626), size: 20),
                ),
                title: const Text(
                  'Leave Group',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: Color(0xFFDC2626),
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  ToliConfirmationDialog.show(
                    context,
                    icon: Icons.exit_to_app_rounded,
                    title: 'Leave Group?',
                    message:
                        'Are you sure you want to leave ${widget.title}? You will no longer receive messages.',
                    confirmText: 'Leave',
                    isDestructive: true,
                    onConfirm: () {
                      widget.onLeaveGroup?.call();
                      Navigator.pop(context);
                    },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom > 0
        ? MediaQuery.of(context).padding.bottom + 2
        : 10.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: ListenableBuilder(
          listenable: _presenter,
          builder: (context, _) {
            final messages = _presenter.messages;
            final act = _presenter.activity;
            final displayMembersCount = widget.isActivityGroup && act != null
                ? '${act.joinedPlayers}/${act.totalPlayers} players · Tap for info'
                : widget.membersCount;

            return Stack(
              children: [
                Column(
                  children: [
                    // 1. Header Bar
                    Container(
                      color: AppColors.primary,
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () => Navigator.of(context).pop(),
                                child: const SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _openGroupDetail,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          widget.avatarInitials,
                                          style: AppTypography.titleMedium.copyWith(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              widget.title,
                                              style: AppTypography.titleMedium.copyWith(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              displayMembersCount,
                                              style: AppTypography.caption.copyWith(
                                                fontSize: 11.5,
                                                color: Colors.white.withValues(alpha: 0.85),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: _shareSingleSystemLink,
                                child: const SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Icon(Icons.share_outlined, color: Colors.white, size: 20),
                                ),
                              ),
                              if (!widget.isActivityGroup)
                                GestureDetector(
                                  onTap: _showCommunityOptionsMenu,
                                  child: const SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: Icon(Icons.more_vert_rounded, color: Colors.white, size: 22),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // 2. Chat Messages List
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          if (_isAttachmentMenuOpen) {
                            setState(() => _isAttachmentMenuOpen = false);
                          }
                        },
                        child: ListView(
                          controller: _scrollController,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          children: [
                            if (messages.isEmpty && !_presenter.isUploadingMedia)
                              _buildEmptyMessages()
                            else ...[
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE2E8F0),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'TODAY',
                                    style: AppTypography.caption.copyWith(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.6,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              ...messages.map(_buildMessageItem),
                              if (_presenter.isUploadingMedia)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: AppColors.primary.withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'Uploading media...',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.primary,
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
                    ),

                    // 3. Composer Input Bar
                    widget.isInactive
                        ? Container(
                            width: double.infinity,
                            padding: EdgeInsets.fromLTRB(16, 14, 16, bottomInset),
                            decoration: const BoxDecoration(
                              color: Color(0xFFF1F5F9),
                              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'This activity has ended. The chat is now closed.',
                              style: AppTypography.caption.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          )
                        : Container(
                            padding: EdgeInsets.fromLTRB(14, 10, 14, bottomInset),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                            ),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    setState(() {
                                      _isAttachmentMenuOpen = !_isAttachmentMenuOpen;
                                    });
                                  },
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: _isAttachmentMenuOpen
                                          ? const Color(0xFFE0F2FE)
                                          : const Color(0xFFF1F5F9),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: _isAttachmentMenuOpen
                                            ? AppColors.primary
                                            : const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: Icon(
                                      _isAttachmentMenuOpen
                                          ? Icons.close_rounded
                                          : Icons.add_rounded,
                                      color: _isAttachmentMenuOpen
                                          ? AppColors.primary
                                          : const Color(0xFF64748B),
                                      size: 22,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(22),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    child: TextField(
                                      controller: _messageController,
                                      maxLength: 1000,
                                      style: AppTypography.bodySubtitle.copyWith(
                                        fontSize: 14,
                                        color: const Color(0xFF0F172A),
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Type something...',
                                        hintStyle: AppTypography.caption.copyWith(
                                          fontSize: 14,
                                          color: const Color(0xFF94A3B8),
                                        ),
                                        border: InputBorder.none,
                                        isDense: true,
                                        counterText: '',
                                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                      ),
                                      onTap: () {
                                        if (_isAtBottom) {
                                          Future.delayed(
                                            const Duration(milliseconds: 280),
                                            () => _scrollToBottom(animated: true),
                                          );
                                        }
                                      },
                                      onSubmitted: (_) => _sendMessage(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: _sendMessage,
                                  child: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primary.withValues(alpha: 0.3),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.send_rounded,
                                      color: Colors.white,
                                      size: 19,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ],
                ),

                // WhatsApp-style floating scroll-to-bottom + unread message count bubble
                if ((!_isAtBottom || _unreadNewMessagesCount > 0) &&
                    !_isAttachmentMenuOpen)
                  Positioned(
                    right: 16,
                    bottom: bottomInset + 74,
                    child: _buildScrollToBottomBubble(),
                  ),

                // Attachment Menu Overlay
                if (_isAttachmentMenuOpen) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _isAttachmentMenuOpen = false),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    bottom: bottomInset + 58,
                    child: ChatAttachmentSheet(
                      onCameraPhoto: () {
                        setState(() => _isAttachmentMenuOpen = false);
                        _pickImage(ImageSource.camera);
                      },
                      onGalleryPhoto: () {
                        setState(() => _isAttachmentMenuOpen = false);
                        _pickImage(ImageSource.gallery);
                      },
                      onVideo: () {
                        setState(() => _isAttachmentMenuOpen = false);
                        _pickVideo();
                      },
                      onPoll: () {
                        setState(() => _isAttachmentMenuOpen = false);
                        _openPollComposer();
                      },
                      onLocation: () {
                        setState(() => _isAttachmentMenuOpen = false);
                        _openLocationPicker();
                      },
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildScrollToBottomBubble() {
    final hasUnread = _unreadNewMessagesCount > 0;
    return GestureDetector(
      key: const ValueKey('chat_scroll_to_bottom_bubble'),
      onTap: () {
        HapticFeedback.lightImpact();
        _scrollToBottom(animated: true);
      },
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: hasUnread ? 12 : 0,
              vertical: hasUnread ? 8 : 0,
            ),
            width: hasUnread ? null : 42,
            height: hasUnread ? 40 : 42,
            decoration: BoxDecoration(
              color: hasUnread ? AppColors.primary : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: hasUnread
                  ? null
                  : Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: (hasUnread ? AppColors.primary : Colors.black)
                      .withValues(alpha: hasUnread ? 0.30 : 0.10),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasUnread) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$_unreadNewMessagesCount',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: hasUnread ? Colors.white : const Color(0xFF475569),
                  size: 24,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyMessages() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 80, bottom: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(color: Color(0xFFEFF6FF), shape: BoxShape.circle),
              child: const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primary, size: 28),
            ),
            const SizedBox(height: 12),
            Text(
              'No messages yet',
              style: AppTypography.titleMedium.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Be the first to start the conversation!',
              style: AppTypography.caption.copyWith(color: const Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageItem(ChatMessageModel msg) {
    if (msg.isSystem) {
      return ChatSystemPill(text: msg.text);
    }

    final isMe = msg.isMe;

    Widget content;
    if (msg.isPoll && msg.pollData != null) {
      content = ChatPollBubble(
        poll: msg.pollData!,
        currentUid: _presenter.currentUid,
        isMe: isMe,
        onVoteOption: (optId) => _presenter.voteOnPoll(msg.id, optId),
      );
    } else if (msg.isLocation && msg.locationData != null) {
      content = ChatLocationBubble(
        location: msg.locationData!,
        isMe: isMe,
        onTap: () => ChatLocationPickerScreen.viewLocation(context, msg.locationData!),
        onOpenGoogleMaps: () => DeepLinkService.openInGoogleMaps(
          latitude: msg.locationData!.latitude,
          longitude: msg.locationData!.longitude,
          label: msg.locationData!.name,
        ),
      );
    } else if (msg.isImage || msg.isVideo) {
      content = ChatMediaBubble(message: msg);
    } else {
      content = Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isMe ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
          border: isMe ? null : Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          msg.text,
          style: AppTypography.bodySubtitle.copyWith(
            fontSize: 14,
            height: 1.4,
            color: isMe ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              msg.sender,
              style: AppTypography.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isMe ? AppColors.primary : const Color(0xFF475569),
              ),
            ),
          ),
          content,
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                msg.time,
                style: AppTypography.caption.copyWith(
                  fontSize: 11,
                  color: const Color(0xFF94A3B8),
                ),
              ),
              if (isMe) ...[
                const SizedBox(width: 4),
                ChatMessageTicks(status: msg.deliveryStatus, onDarkBubble: false),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
