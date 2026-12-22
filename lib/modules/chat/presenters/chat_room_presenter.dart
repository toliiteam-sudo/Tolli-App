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
  ActivityModel? _activity;
  List<PlayerModel> _participants = [];
  bool _isUploadingMedia = false;
  bool _isSending = false;

  StreamSubscription<List<ChatMessageModel>>? _messagesSub;
  StreamSubscription<ActivityModel?>? _activitySub;
  StreamSubscription<List<PlayerModel>>? _participantsSub;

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
    _messagesSub?.cancel();
    _activitySub?.cancel();
    _participantsSub?.cancel();
    super.dispose();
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
    _isSending = true;
    notifyListeners();
    try {
      return await _communityRepo.sendCommunityMessage(
        communityId: roomId,
        senderId: currentUid,
        senderName: _senderName,
        senderPhotoUrl: _senderPhotoUrl,
        text: text,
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

  Future<String?> pickAndSendVideo() async {
    if (currentUid.isEmpty) return 'Please sign in first.';
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 45),
      );
      if (file == null) return null;

      _isUploadingMedia = true;
      notifyListeners();

      final uploaded = await _communityRepo.uploadChatMediaWithMeta(
        communityId: roomId,
        mediaFile: file,
        isVideo: true,
      );
      if (uploaded == null) return 'Failed to upload video. Please try again.';

      await _communityRepo.sendVideoMessage(
        communityId: roomId,
        senderId: currentUid,
        senderName: _senderName,
        senderPhotoUrl: _senderPhotoUrl,
        mediaUrl: uploaded.url,
        mediaAssetId: uploaded.mediaId,
        mediaMimeType: uploaded.mimeType ?? 'video/mp4',
        mediaName: file.name,
        isActivityGroup: isActivityGroup,
        roomTitle: _effectiveRoomTitle,
      );
      return null;
    } catch (e) {
      return 'Video error: ${e.toString().split('\n').first}';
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
