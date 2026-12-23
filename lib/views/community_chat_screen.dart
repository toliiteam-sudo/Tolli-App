import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../constants/app_colors.dart';
import '../core/theme/tolii_colors.dart';
import '../core/theme/tolii_theme.dart';
import '../core/theme/tolii_typography.dart';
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
import '../modules/chat/widgets/chat_reply_preview.dart';
import '../modules/chat/widgets/chat_swipe_message.dart';
import '../modules/chat/widgets/chat_system_pill.dart';
import '../modules/chat/widgets/chat_typing_indicator.dart';
import '../modules/chat/widgets/create_poll_sheet.dart';
import '../modules/chat/widgets/toli_chat_wallpaper.dart';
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

class _CommunityChatScreenState extends State<CommunityChatScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _messageController = TextEditingController();
  final FocusNode _composerFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  late final ChatRoomPresenter _presenter;

  // Shared conversation-level horizontal offset for coordinated timestamp reveal.
  static const double _maxTimestampRevealOffset = 68.0;
  static const double _timestampHapticThreshold = 46.0;
  final ValueNotifier<double> _timestampDragOffset = ValueNotifier<double>(0.0);
  late final AnimationController _timestampResetController;
  double _timestampResetStart = 0.0;
  bool _hasTriggeredTimestampHaptic = false;

  bool _isAttachmentMenuOpen = false;
  bool _hasText = false;
  bool _hasDoneInitialScroll = false;
  bool _isAtBottom = true;
  bool _isPreservingScrollForPagination = false;
  int _lastMsgCount = 0;
  int _unreadNewMessagesCount = 0;
  final Set<String> _knownMessageIds = {};
  final Set<String> _animateMessageIds = {};
  Timer? _typingIdleTimer;

  @override
  void initState() {
    super.initState();
    _timestampResetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_timestampResetController.value);
        _timestampDragOffset.value = _timestampResetStart * (1.0 - t);
      });
    _scrollController.addListener(_onScrollChanged);
    _messageController.addListener(_onComposerTextChanged);
    _presenter = ChatRoomPresenter(
      roomId: widget.communityId,
      isActivityGroup: widget.isActivityGroup,
      roomTitle: widget.title,
      initialActivity: widget.initialActivity,
    )..init();
    _presenter.addListener(_onPresenterUpdated);
  }

  void _onComposerTextChanged() {
    final nonEmpty = _messageController.text.trim().isNotEmpty;
    if (nonEmpty != _hasText) {
      setState(() => _hasText = nonEmpty);
    }
    if (nonEmpty) {
      _presenter.emitTypingStart();
      _typingIdleTimer?.cancel();
      _typingIdleTimer = Timer(const Duration(seconds: 3), () {
        _presenter.emitTypingStop();
      });
    } else {
      _typingIdleTimer?.cancel();
      _presenter.emitTypingStop();
    }
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final nearBottom = (position.maxScrollExtent - position.pixels) <= 120;
    if (nearBottom != _isAtBottom || (nearBottom && _unreadNewMessagesCount > 0)) {
      setState(() {
        _isAtBottom = nearBottom;
        if (nearBottom) {
          _unreadNewMessagesCount = 0;
        }
      });
    }

    // Load older messages when scrolling near the top of the conversation.
    if (position.pixels <= 80 &&
        _hasDoneInitialScroll &&
        !_isPreservingScrollForPagination &&
        _presenter.hasMoreHistory &&
        !_presenter.isLoadingOlder) {
      _loadOlderMessagesPreservingPosition();
    }
  }

  Future<void> _loadOlderMessagesPreservingPosition() async {
    if (!_scrollController.hasClients) return;
    _isPreservingScrollForPagination = true;
    final prevMaxExtent = _scrollController.position.maxScrollExtent;
    final prevPixels = _scrollController.position.pixels;

    try {
      final added = await _presenter.loadOlderMessages();
      if (added > 0 && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scrollController.hasClients) return;
          final nextMaxExtent = _scrollController.position.maxScrollExtent;
          final delta = nextMaxExtent - prevMaxExtent;
          if (delta > 0) {
            final target = (prevPixels + delta).clamp(0.0, nextMaxExtent);
            _scrollController.jumpTo(target);
          }
        });
      }
    } finally {
      _isPreservingScrollForPagination = false;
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

  String _messageStableKey(ChatMessageModel m) {
    if (m.clientTempId != null && m.clientTempId!.isNotEmpty) {
      return m.clientTempId!;
    }
    return m.id;
  }

  void _onPresenterUpdated() {
    final msgs = _presenter.messages;
    final nextCount = msgs.length;

    if (!_hasDoneInitialScroll && nextCount > 0) {
      _hasDoneInitialScroll = true;
      _lastMsgCount = nextCount;
      for (final m in msgs) {
        final key = _messageStableKey(m);
        if (key.isNotEmpty) _knownMessageIds.add(key);
      }
      _scrollToBottom(animated: false);
      return;
    }

    if (_isPreservingScrollForPagination) {
      for (final m in msgs) {
        final key = _messageStableKey(m);
        if (key.isNotEmpty) _knownMessageIds.add(key);
      }
      _lastMsgCount = nextCount;
      return;
    }

    if (nextCount > _lastMsgCount) {
      final newMsgs = msgs.where((m) {
        final key = _messageStableKey(m);
        return key.isNotEmpty && !_knownMessageIds.contains(key);
      }).toList();
      for (final m in newMsgs) {
        final key = _messageStableKey(m);
        _knownMessageIds.add(key);
        _animateMessageIds.add(key);
      }
      final prevLast = _lastMsgCount;
      _lastMsgCount = nextCount;

      final sentByMe = newMsgs.any((m) => m.isMe);
      if (sentByMe || _isAtBottom) {
        _scrollToBottom(animated: true);
      } else {
        final incomingCount = newMsgs.where((m) => !m.isMe && !m.isSystem).length;
        final fallbackDelta = nextCount - prevLast;
        setState(() {
          _unreadNewMessagesCount += incomingCount > 0 ? incomingCount : fallbackDelta;
        });
      }
    } else {
      for (final m in msgs) {
        final key = _messageStableKey(m);
        if (key.isNotEmpty) _knownMessageIds.add(key);
      }
      _lastMsgCount = nextCount;
    }
  }

  void _handleSharedTimestampDragUpdate(double dx) {
    if (_timestampResetController.isAnimating) {
      _timestampResetController.stop();
    }
    final next = (_timestampDragOffset.value + dx)
        .clamp(-_maxTimestampRevealOffset, 0.0);
    if (next <= -_timestampHapticThreshold && !_hasTriggeredTimestampHaptic) {
      _hasTriggeredTimestampHaptic = true;
      HapticFeedback.lightImpact();
    } else if (next > -_timestampHapticThreshold && _hasTriggeredTimestampHaptic) {
      _hasTriggeredTimestampHaptic = false;
    }
    _timestampDragOffset.value = next;
  }

  void _handleSharedTimestampDragEnd() {
    _hasTriggeredTimestampHaptic = false;
    _timestampResetStart = _timestampDragOffset.value;
    if (_timestampResetStart.abs() > 0.5) {
      _timestampResetController.forward(from: 0.0);
    } else {
      _timestampDragOffset.value = 0.0;
    }
  }

  @override
  void dispose() {
    _typingIdleTimer?.cancel();
    _timestampResetController.dispose();
    _timestampDragOffset.dispose();
    _scrollController.removeListener(_onScrollChanged);
    _messageController.removeListener(_onComposerTextChanged);
    _presenter.removeListener(_onPresenterUpdated);
    _presenter.dispose();
    _messageController.dispose();
    _composerFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    _typingIdleTimer?.cancel();
    _presenter.emitTypingStop();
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

  void _startReply(ChatMessageModel msg) {
    if (msg.isSystem) return;
    _presenter.setReplyingTo(msg);
    _composerFocusNode.requestFocus();
  }

  void _showMessageActions(ChatMessageModel msg) {
    if (msg.isSystem) return;
    final copyable = msg.text.trim();

    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(ctx).padding.bottom + 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (copyable.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    copyable,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ToliiTypography.supporting.copyWith(
                      color: ToliiColors.lightTextSecondary,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
            ],
            ListTile(
              leading: const Icon(Icons.reply_rounded, color: AppColors.primary, size: 20),
              title: Text(
                'Reply',
                style: ToliiTypography.body.copyWith(
                  fontWeight: FontWeight.w500,
                  color: ToliiColors.lightTextPrimary,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _startReply(msg);
              },
            ),
            if (copyable.isNotEmpty) ...[
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: AppColors.primary, size: 20),
                title: Text(
                  'Copy message',
                  style: ToliiTypography.body.copyWith(
                    fontWeight: FontWeight.w500,
                    color: ToliiColors.lightTextPrimary,
                  ),
                ),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: copyable));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Message copied'),
                      duration: Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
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
              style: ToliiTypography.sectionHeading.copyWith(
                color: ToliiColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.membersCount,
              style: ToliiTypography.supporting.copyWith(
                color: ToliiColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 16),
            if (widget.onLeaveGroup != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.exit_to_app_rounded,
                    color: Color(0xFFDC2626),
                    size: 20,
                  ),
                ),
                title: Text(
                  'Leave Group',
                  style: ToliiTypography.primaryButton.copyWith(
                    color: const Color(0xFFDC2626),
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

  String _formatDateLabel(DateTime? dt) {
    if (dt == null) return 'TODAY';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'TODAY';
    if (diff == 1) return 'YESTERDAY';
    const months = [
      'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
      'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
    ];
    final month = months[(dt.month - 1).clamp(0, 11)];
    if (dt.year == now.year) {
      return '${dt.day} $month';
    }
    return '${dt.day} $month ${dt.year}';
  }

  bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isSameSenderGroup(ChatMessageModel a, ChatMessageModel b) {
    if (a.isSystem || b.isSystem) return false;
    if (!_isSameDay(a.createdAt, b.createdAt)) return false;
    if (a.senderId.isNotEmpty && b.senderId.isNotEmpty) {
      return a.senderId == b.senderId;
    }
    return a.isMe == b.isMe && a.sender == b.sender;
  }

  String _senderInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom > 0
        ? MediaQuery.of(context).padding.bottom + 4
        : 10.0;

    return PopScope(
      canPop: !_isAttachmentMenuOpen && !_composerFocusNode.hasFocus,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isAttachmentMenuOpen) {
          setState(() => _isAttachmentMenuOpen = false);
          return;
        }
        if (_composerFocusNode.hasFocus) {
          _composerFocusNode.unfocus();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: ToliiTheme.overlayStyle(false),
        child: Scaffold(
          backgroundColor: context.toliiBg,
          body: ListenableBuilder(
            listenable: _presenter,
            builder: (context, _) {
              final messages = _presenter.messages;
              final act = _presenter.activity;
              final typingNames = _presenter.typingUserNames;
              final typingSubtitle = typingNames.isEmpty
                  ? null
                  : typingNames.length == 1
                      ? '${typingNames.first} is typing...'
                      : '${typingNames.length} people typing...';
              final displayMembersCount = typingSubtitle ??
                  (widget.isActivityGroup && act != null
                      ? '${act.joinedPlayers}/${act.totalPlayers} players · Tap for info'
                      : widget.membersCount);

              return Stack(
                children: [
                  Column(
                    children: [
                      // 1. Compact Header Bar
                      Container(
                        color: AppColors.primary,
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            child: Row(
                              children: [
                                IconButton(
                                  onPressed: () {
                                    _composerFocusNode.unfocus();
                                    Navigator.of(context).pop();
                                  },
                                  icon: const Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _openGroupDetail,
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white.withValues(alpha: 0.4),
                                              width: 1.5,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            widget.avatarInitials,
                                            style: ToliiTypography.primaryButton.copyWith(
                                              fontSize: 13.5,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                widget.title,
                                                style: ToliiTypography.cardTitle.copyWith(
                                                  fontSize: 15.5,
                                                  color: Colors.white,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 1),
                                              AnimatedSwitcher(
                                                duration: const Duration(milliseconds: 180),
                                                child: Text(
                                                  displayMembersCount,
                                                  key: ValueKey(displayMembersCount),
                                                  style: ToliiTypography.metadata.copyWith(
                                                    fontSize: 11.5,
                                                    color: typingSubtitle != null
                                                        ? const Color(0xFFBFDBFE)
                                                        : Colors.white.withValues(alpha: 0.85),
                                                    fontWeight: typingSubtitle != null
                                                        ? FontWeight.w500
                                                        : FontWeight.w400,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: _shareSingleSystemLink,
                                  icon: const Icon(
                                    Icons.share_outlined,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                if (widget.isActivityGroup)
                                  IconButton(
                                    onPressed: _openGroupDetail,
                                    icon: const Icon(
                                      Icons.info_outline_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  )
                                else
                                  IconButton(
                                    onPressed: _showCommunityOptionsMenu,
                                    icon: const Icon(
                                      Icons.more_vert_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 2. Chat Messages List over community-specific doodle wallpaper
                      Expanded(
                        child: ToliCommunityChatWallpaper.forRoom(
                          title: widget.title,
                          sportCategory: _presenter.activity?.sportCategory,
                          child: GestureDetector(
                            onTap: () {
                              if (_isAttachmentMenuOpen) {
                                setState(() => _isAttachmentMenuOpen = false);
                              }
                              _composerFocusNode.unfocus();
                            },
                            child: _buildMessagesBody(messages, typingNames),
                          ),
                        ),
                      ),

                      // 3. Modern Expanding Composer Bar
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
                                style: ToliiTypography.supporting.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: context.toliiTextSecondary,
                                ),
                              ),
                            )
                          : _buildComposer(bottomInset),
                    ],
                  ),

                  // Floating scroll-to-bottom + unread count pill
                  Positioned(
                    right: 16,
                    bottom: bottomInset + 76,
                    child: AnimatedScale(
                      scale: (!_isAtBottom || _unreadNewMessagesCount > 0) &&
                              !_isAttachmentMenuOpen
                          ? 1.0
                          : 0.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      child: AnimatedOpacity(
                        opacity: (!_isAtBottom || _unreadNewMessagesCount > 0) &&
                                !_isAttachmentMenuOpen
                            ? 1.0
                            : 0.0,
                        duration: const Duration(milliseconds: 150),
                        child: _buildScrollToBottomBubble(),
                      ),
                    ),
                  ),

                  // Attachment Menu Overlay (Camera, Photo, Poll, Location — NO Video)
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
                      bottom: bottomInset + 64,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.88, end: 1.0),
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        builder: (context, scale, child) {
                          return Transform.scale(
                            scale: scale,
                            alignment: Alignment.bottomLeft,
                            child: Opacity(
                              opacity: ((scale - 0.88) / 0.12).clamp(0.0, 1.0),
                              child: child,
                            ),
                          );
                        },
                        child: ChatAttachmentSheet(
                          onCameraPhoto: () {
                            setState(() => _isAttachmentMenuOpen = false);
                            _pickImage(ImageSource.camera);
                          },
                          onGalleryPhoto: () {
                            setState(() => _isAttachmentMenuOpen = false);
                            _pickImage(ImageSource.gallery);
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
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMessagesBody(
    List<ChatMessageModel> messages,
    List<String> typingNames,
  ) {
    if (_presenter.isLoadingInitial && messages.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.primary),
        ),
      );
    }

    if (messages.isEmpty && !_presenter.isUploadingMedia) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [_buildEmptyMessages()],
      );
    }

    return ListView.builder(
      controller: _scrollController,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      itemCount: messages.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildHistoryHeader();
        }
        if (index == messages.length + 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (typingNames.isNotEmpty)
                ChatTypingIndicator(
                  label: typingNames.length == 1
                      ? '${typingNames.first} typing'
                      : '${typingNames.length} typing',
                ),
              if (_presenter.isUploadingMedia) _buildUploadingIndicator(),
            ],
          );
        }

        final msgIndex = index - 1;
        final msg = messages[msgIndex];
        final prev = msgIndex > 0 ? messages[msgIndex - 1] : null;
        final next = msgIndex < messages.length - 1 ? messages[msgIndex + 1] : null;

        final showDateHeader = prev == null || !_isSameDay(prev.createdAt, msg.createdAt);
        final isFirstInGroup = prev == null || !_isSameSenderGroup(prev, msg);
        final isLastInGroup = next == null || !_isSameSenderGroup(msg, next);

        final stableKey = _messageStableKey(msg);
        return Column(
          key: ValueKey(stableKey.isNotEmpty ? 'msg_$stableKey' : 'idx_$msgIndex'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDateHeader) _buildDateSeparator(msg.createdAt),
            _buildMessageItem(
              msg,
              isFirstInGroup: isFirstInGroup,
              isLastInGroup: isLastInGroup,
            ),
          ],
        );
      },
    );
  }

  Widget _buildHistoryHeader() {
    if (_presenter.isLoadingOlder) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
          ),
        ),
      );
    }
    if (!_presenter.hasMoreHistory && _presenter.messages.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12, top: 4),
        child: Center(
          child: Text(
            'Beginning of conversation',
            style: ToliiTypography.metadata.copyWith(
              color: const Color(0xFF94A3B8),
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildDateSeparator(DateTime? dt) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFE2E8F0).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            _formatDateLabel(dt),
            style: ToliiTypography.metadata.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUploadingIndicator() {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.25),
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
              'Uploading photo...',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(double bottomInset) {
    final replyingTo = _presenter.replyingTo;
    return Container(
      padding: EdgeInsets.fromLTRB(12, 8, 12, bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: replyingTo != null
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ChatReplyPreviewCard(
                      preview: ChatReplyPreview.fromMessage(replyingTo),
                      onCancel: _presenter.clearReply,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _isAttachmentMenuOpen = !_isAttachmentMenuOpen;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _isAttachmentMenuOpen
                      ? const Color(0xFFEFF6FF)
                      : const Color(0xFFF1F5F9),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _isAttachmentMenuOpen
                        ? AppColors.primary
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: AnimatedRotation(
                  turns: _isAttachmentMenuOpen ? 0.125 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.add_rounded,
                    color: _isAttachmentMenuOpen
                        ? AppColors.primary
                        : const Color(0xFF475569),
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 42, maxHeight: 120),
              decoration: BoxDecoration(
                color: context.toliiBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: context.toliiBorder),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: _messageController,
                focusNode: _composerFocusNode,
                minLines: 1,
                maxLines: 5,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                style: ToliiTypography.inputText.copyWith(
                  color: context.toliiTextPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'Message...',
                  hintStyle: ToliiTypography.inputHint.copyWith(
                    color: const Color(0xFF94A3B8),
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                ),
                onTap: () {
                  if (_isAttachmentMenuOpen) {
                    setState(() => _isAttachmentMenuOpen = false);
                  }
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
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: GestureDetector(
              onTap: _hasText ? _sendMessage : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _hasText ? AppColors.primary : const Color(0xFFE2E8F0),
                  shape: BoxShape.circle,
                  boxShadow: _hasText
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: AnimatedScale(
                  scale: _hasText ? 1.0 : 0.9,
                  duration: const Duration(milliseconds: 160),
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    color: _hasText ? Colors.white : const Color(0xFF94A3B8),
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
        ],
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
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: hasUnread ? 12 : 0,
          vertical: hasUnread ? 8 : 0,
        ),
        width: hasUnread ? null : 40,
        height: hasUnread ? 38 : 40,
        decoration: BoxDecoration(
          color: hasUnread ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: hasUnread ? null : Border.all(color: context.toliiBorder),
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
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$_unreadNewMessagesCount',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 5),
            ],
            Icon(
              Icons.keyboard_arrow_down_rounded,
              color: hasUnread ? Colors.white : const Color(0xFF475569),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyMessages() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 100, bottom: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: Color(0xFFEFF6FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: AppColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No messages yet',
              style: ToliiTypography.cardTitle.copyWith(
                color: context.toliiTextPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Be the first to start the conversation!',
              style: ToliiTypography.supporting.copyWith(
                color: context.toliiTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageItem(
    ChatMessageModel msg, {
    required bool isFirstInGroup,
    required bool isLastInGroup,
  }) {
    if (msg.isSystem) {
      return ChatSystemPill(text: msg.text);
    }

    final isMe = msg.isMe;
    final replyPreview = _presenter.resolveReplyPreview(msg);

    // Modern WhatsApp-inspired fully rounded bubble geometry: all 4 corners softly rounded.
    final double cornerRadius = (isFirstInGroup && isLastInGroup) ? 20.0 : 17.0;
    final bubbleRadius = BorderRadius.circular(cornerRadius);

    final bool isInteractiveCard = msg.isPoll || msg.isLocation;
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
      content = GestureDetector(
        onLongPress: () => _showMessageActions(msg),
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.74),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primary : Colors.white,
            borderRadius: bubbleRadius,
            border: isMe ? null : Border.all(color: context.toliiBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x08000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (replyPreview != null) ...[
                ChatReplyPreviewCard(
                  preview: replyPreview,
                  onOutgoingBubble: isMe,
                ),
                const SizedBox(height: 6),
              ],
              Text(
                msg.text,
                style: ToliiTypography.body.copyWith(
                  height: 1.38,
                  color: isMe ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final row = ChatSwipeMessage(
      enabled: !isInteractiveCard,
      timestamp: msg.time,
      onReply: () => _startReply(msg),
      sharedTimestampOffset: _timestampDragOffset,
      onSharedTimestampDragUpdate: _handleSharedTimestampDragUpdate,
      onSharedTimestampDragEnd: _handleSharedTimestampDragEnd,
      child: Padding(
        padding: EdgeInsets.only(bottom: isLastInGroup ? 10 : 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            if (!isMe) ...[
              if (isLastInGroup)
                Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.only(right: 8, bottom: 2),
                  decoration: const BoxDecoration(
                    color: Color(0xFFEFF6FF),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _senderInitials(msg.sender),
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                )
              else
                const SizedBox(width: 36),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (!isMe && isFirstInGroup)
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 3),
                      child: Text(
                        msg.sender,
                        style: ToliiTypography.metadata.copyWith(
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  content,
                  if (isMe && (isLastInGroup || msg.isSending)) ...[
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: ChatMessageTicks(
                        status: msg.deliveryStatus,
                        onDarkBubble: false,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final animKey = _messageStableKey(msg);
    if (_animateMessageIds.contains(animKey)) {
      return TweenAnimationBuilder<double>(
        key: ValueKey('anim_$animKey'),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        onEnd: () => _animateMessageIds.remove(animKey),
        builder: (context, value, child) {
          final dx = (isMe ? 28.0 : -24.0) * (1.0 - value);
          final dy = (isMe ? 12.0 : 4.0) * (1.0 - value);
          final scale = isMe ? (0.90 + 0.10 * value) : (0.96 + 0.04 * value);
          return Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(dx, dy),
              child: Transform.scale(
                scale: scale,
                alignment: isMe ? Alignment.bottomRight : Alignment.bottomLeft,
                child: child,
              ),
            ),
          );
        },
        child: row,
      );
    }

    return row;
  }
}
