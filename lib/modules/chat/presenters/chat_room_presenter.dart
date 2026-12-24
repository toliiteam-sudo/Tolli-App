import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../controllers/auth_controller.dart';
import '../../../controllers/notification_controller.dart';
import '../../../core/realtime/socket_service.dart';
import '../../../models/activity_model.dart';
import '../../../repositories/activity_repository.dart';
import '../../../repositories/community_repository.dart';
import '../models/chat_module_models.dart';

/// Presenter managing real-time chat messages, media/poll/location sends, and read receipts.
class ChatRoomPresenter extends ChangeNotifier {
  final String roomId;
  final bool isActivityGroup;
  final String? roomTitle;
  final CommunityRepository _communityRepo;
  final ActivityRepository _activityRepo;

  List<ChatMessageModel> _messages = [];
  Map<String, ChatMessageModel> _messagesById = const {};
  ActivityModel? _activity;
  List<PlayerModel> _participants = [];
  bool _isUploadingMedia = false;
  bool _isSending = false;
  bool _isLoadingInitial = true;
  bool _isLoadingOlder = false;
  bool _hasMoreHistory = true;
  ChatMessageModel? _replyingTo;
  final Map<String, String> _typingUsers = {};
  Timer? _typingExpiryTimer;

  StreamSubscription<List<ChatMessageModel>>? _messagesSub;
  StreamSubscription<ActivityModel?>? _activitySub;
  StreamSubscription<List<PlayerModel>>? _participantsSub;
  StreamSubscription<Map<String, dynamic>>? _typingStartSub;
  StreamSubscription<Map<String, dynamic>>? _typingStopSub;

  ChatRoomPresenter({
    required this.roomId,
    required this.isActivityGroup,
    this.roomTitle,
    ActivityModel? initialActivity,
    CommunityRepository? communityRepo,
    ActivityRepository? activityRepo,
  })  : _activity = initialActivity,
        _communityRepo = communityRepo ?? CommunityRepository(),
        _activityRepo = activityRepo ?? ActivityRepository();

  List<ChatMessageModel> get messages => _messages;
  ActivityModel? get activity => _activity;
  List<PlayerModel> get participants => _participants;
  bool get isUploadingMedia => _isUploadingMedia;
  bool get isSending => _isSending;
  bool get isLoadingInitial => _isLoadingInitial;
  bool get isLoadingOlder => _isLoadingOlder;
  bool get hasMoreHistory => _hasMoreHistory;
  ChatMessageModel? get replyingTo => _replyingTo;
  List<String> get typingUserNames => _typingUsers.values.toList(growable: false);

  void setReplyingTo(ChatMessageModel? message) {
    if (_replyingTo?.id == message?.id) return;
    _replyingTo = message;
    notifyListeners();
  }

  void clearReply() {
    if (_replyingTo == null) return;
    _replyingTo = null;
    notifyListeners();
  }

  /// Resolves a quoted reply preview in O(1) from message metadata or cached history map.
  ChatReplyPreview? resolveReplyPreview(ChatMessageModel msg) {
    final targetId = msg.replyToMessageId ?? msg.replyTo?.messageId;
    final cached = (targetId != null && targetId.isNotEmpty)
        ? _messagesById[targetId]
        : null;

    if (msg.replyTo != null) {
      final p = msg.replyTo!;
      if (currentUid.isNotEmpty && p.senderId == currentUid && p.senderName != 'You') {
        return ChatReplyPreview(
          messageId: p.messageId,
          senderId: p.senderId,
          senderName: 'You',
          text: p.text,
          type: p.type,
          mediaUrl: p.mediaUrl,
        );
      }
      if (p.senderName == 'You' &&
          p.senderId.isNotEmpty &&
          p.senderId != currentUid &&
          cached != null &&
          cached.sender.trim().isNotEmpty) {
        return ChatReplyPreview(
          messageId: p.messageId,
          senderId: p.senderId,
          senderName: cached.sender,
          text: p.text,
          type: p.type,
          mediaUrl: p.mediaUrl,
        );
      }
      return p;
    }
    if (targetId == null || targetId.isEmpty) return null;
    if (cached != null) {
      return ChatReplyPreview.fromMessage(cached);
    }
    return ChatReplyPreview(
      messageId: targetId,
      senderName: 'Original message',
      text: 'Message unavailable',
    );
  }

  String get currentUid => AuthController.instance.currentUserId ?? '';

  String get _senderName {
    final name = AuthController.instance.state.displayName.trim();
    return name.isNotEmpty ? name : 'Player';
  }

  String? get _senderPhotoUrl => AuthController.instance.state.photoUrl;

  String get _effectiveRoomTitle {
    if (_activity != null && _activity!.title.trim().isNotEmpty) {
      return '${_activity!.title.trim()} Chat';
    }
    return roomTitle ?? '';
  }

  void init() {
    NotificationController.instance.enterChatRoom(
      roomId,
      isActivityGroup: isActivityGroup,
    );
    _messagesSub?.cancel();
    _messagesSub = _communityRepo
        .watchCommunityMessages(
      communityId: roomId,
      currentUid: currentUid,
      isActivityGroup: isActivityGroup,
    )
        .listen((list) {
      _messages = list;
      _messagesById = {
        for (final m in list)
          if (m.id.isNotEmpty) m.id: m,
      };
      _isLoadingInitial = false;
      _hasMoreHistory = _communityRepo.hasMoreMessages(roomId);
      notifyListeners();

      if (currentUid.isNotEmpty) {
        _communityRepo.markMessagesDeliveredAndRead(
          communityId: roomId,
          uid: currentUid,
          messages: list,
          isActivityGroup: isActivityGroup,
        );
      }
    });

    _typingStartSub?.cancel();
    _typingStartSub = SocketService.instance.onTypingStart.listen((evt) {
      if (evt['roomId']?.toString() != roomId) return;
      final uid = evt['userId']?.toString() ?? evt['senderId']?.toString() ?? '';
      if (uid.isEmpty || uid == currentUid) return;
      final name = evt['userName']?.toString() ?? evt['name']?.toString() ?? 'Someone';
      _typingUsers[uid] = name;
      _typingExpiryTimer?.cancel();
      _typingExpiryTimer = Timer(const Duration(seconds: 6), () {
        if (_typingUsers.isNotEmpty) {
          _typingUsers.clear();
          notifyListeners();
        }
      });
      notifyListeners();
    });

    _typingStopSub?.cancel();
    _typingStopSub = SocketService.instance.onTypingStop.listen((evt) {
      if (evt['roomId']?.toString() != roomId) return;
      final uid = evt['userId']?.toString() ?? evt['senderId']?.toString() ?? '';
      if (uid.isEmpty) return;
      if (_typingUsers.remove(uid) != null) {
        notifyListeners();
      }
    });

    if (isActivityGroup) {
      _activitySub?.cancel();
      _activitySub = _activityRepo
          .watchActivityDetail(roomId, currentUid: currentUid)
          .listen((act) {
        if (act != null) {
          _activity = act;
          notifyListeners();
        }
      });

      _participantsSub?.cancel();
      _participantsSub = _activityRepo.watchActivityParticipants(roomId).listen((players) {
        _participants = players;
        notifyListeners();
      });
    }
  }

  @override
  void dispose() {
    NotificationController.instance.leaveChatRoom(roomId);
    unawaited(SocketService.instance.emitTypingStop(roomId));
    _typingExpiryTimer?.cancel();
    _typingStartSub?.cancel();
    _typingStopSub?.cancel();
    _messagesSub?.cancel();
    _activitySub?.cancel();
    _participantsSub?.cancel();
    super.dispose();
  }

  /// Loads older historical messages when user scrolls near the top of the conversation.
  /// Returns the number of newly prepended messages.
  Future<int> loadOlderMessages() async {
    if (_isLoadingOlder || !_hasMoreHistory || currentUid.isEmpty) return 0;
    _isLoadingOlder = true;
    notifyListeners();
    try {
      final added = await _communityRepo.loadOlderMessages(
        communityId: roomId,
        currentUid: currentUid,
      );
      _hasMoreHistory = _communityRepo.hasMoreMessages(roomId);
      return added;
    } finally {
      _isLoadingOlder = false;
      notifyListeners();
    }
  }

  void emitTypingStart() {
    unawaited(SocketService.instance.emitTypingStart(roomId));
  }

  void emitTypingStop() {
    unawaited(SocketService.instance.emitTypingStop(roomId));
  }

  Future<bool> sendText(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || currentUid.isEmpty) return false;
    final replyTarget = _replyingTo;
    final replyPreview =
        replyTarget != null ? ChatReplyPreview.fromMessage(replyTarget) : null;
    _replyingTo = null;
    _isSending = true;
    notifyListeners();
    try {
      return await _communityRepo.sendCommunityMessage(
        communityId: roomId,
        senderId: currentUid,
        senderName: _senderName,
        senderPhotoUrl: _senderPhotoUrl,
        text: text,
        replyToMessageId: replyTarget?.id,
        replyTo: replyPreview,
        isActivityGroup: isActivityGroup,
        roomTitle: _effectiveRoomTitle,
      );
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  Future<String?> pickAndSendImage(ImageSource source) async {
    if (currentUid.isEmpty) return 'Please sign in first.';
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: source,
        imageQuality: 65,
        maxWidth: 1080,
        maxHeight: 1080,
      );
      if (file == null) return null;

      _isUploadingMedia = true;
      notifyListeners();

      final uploaded = await _communityRepo.uploadChatMediaWithMeta(
        communityId: roomId,
        mediaFile: file,
        isVideo: false,
      );
      if (uploaded == null) return 'Failed to upload photo. Please try again.';

      await _communityRepo.sendImageMessage(
        communityId: roomId,
        senderId: currentUid,
        senderName: _senderName,
        senderPhotoUrl: _senderPhotoUrl,
        imageUrl: uploaded.url,
        mediaAssetId: uploaded.mediaId,
        mediaMimeType: uploaded.mimeType,
        mediaName: file.name,
        isActivityGroup: isActivityGroup,
        roomTitle: _effectiveRoomTitle,
      );
      return null;
    } catch (e) {
      return 'Photo error: ${e.toString().split('\n').first}';
    } finally {
      _isUploadingMedia = false;
      notifyListeners();
    }
  }

  Future<bool> sendLocation(ChatLocationData location) async {
    if (currentUid.isEmpty) return false;
    return _communityRepo.sendLocationMessage(
      communityId: roomId,
      senderId: currentUid,
      senderName: _senderName,
      senderPhotoUrl: _senderPhotoUrl,
      location: location,
      isActivityGroup: isActivityGroup,
      roomTitle: _effectiveRoomTitle,
    );
  }

  Future<bool> createPoll({
    required String question,
    required List<String> options,
    bool allowMultiple = false,
  }) async {
    if (currentUid.isEmpty) return false;
    return _communityRepo.sendPollMessage(
      communityId: roomId,
      senderId: currentUid,
      senderName: _senderName,
      senderPhotoUrl: _senderPhotoUrl,
      question: question,
      options: options,
      allowMultiple: allowMultiple,
      isActivityGroup: isActivityGroup,
      roomTitle: _effectiveRoomTitle,
    );
  }

  Future<void> voteOnPoll(String messageId, String optionId) async {
    if (currentUid.isEmpty) return;
    await _communityRepo.voteOnPoll(
      communityId: roomId,
      messageId: messageId,
      uid: currentUid,
      optionId: optionId,
      isActivityGroup: isActivityGroup,
    );
  }
}
