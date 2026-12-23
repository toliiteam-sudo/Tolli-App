import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/realtime/socket_service.dart';
import '../models/chat_message_model.dart';
import '../modules/chat/services/chat_api_service.dart';
import '../modules/communities/controllers/communities_controller.dart';

class ActivityConversationSummary {
  final String id;
  final String activityId;
  final String title;
  final String lastMessage;
  final DateTime? lastMessageTime;
  final int participantCount;
  final bool isActive;
  final int unreadCount;

  const ActivityConversationSummary({
    required this.id,
    required this.activityId,
    required this.title,
    required this.lastMessage,
    this.lastMessageTime,
    required this.participantCount,
    this.isActive = true,
    this.unreadCount = 0,
  });

  factory ActivityConversationSummary.fromDto(ChatRoomSummaryDto dto) {
    return ActivityConversationSummary(
      id: dto.id,
      activityId: dto.activityId ?? dto.id,
      title: dto.title,
      lastMessage: dto.lastMessageText.isNotEmpty
          ? dto.lastMessageText
          : 'Tap to open activity group chat',
      lastMessageTime: dto.lastMessageAt,
      participantCount: 1,
      isActive: dto.isActive,
      unreadCount: dto.unreadCount,
    );
  }
}

/// Module 5 REST + Socket.IO backed repository replacing Firestore chat collections & Storage.
class CommunityRepository {
  static final CommunityRepository _instance = CommunityRepository._internal();
  factory CommunityRepository() => _instance;

  ChatApiService _chatApi;
  SocketService _socket;

  final Map<String, List<ChatMessageModel>> _roomMessages = {};
  final Map<String, StreamController<List<ChatMessageModel>>> _roomControllers =
      {};
  final Map<String, bool> _roomHasMore = {};
  final Map<String, bool> _roomLoadingOlder = {};
  final Set<String> _markedReadIds = <String>{};

  CommunityRepository._internal()
      : _chatApi = ChatApiService(),
        _socket = SocketService.instance;

  /// Injectable constructor for isolated unit tests.
  CommunityRepository.withDependencies({
    ChatApiService? chatApi,
    SocketService? socket,
  })  : _chatApi = chatApi ?? ChatApiService(),
        _socket = socket ?? SocketService.instance;

  @visibleForTesting
  void configureForTest({
    ChatApiService? chatApi,
    SocketService? socket,
  }) {
    if (chatApi != null) _chatApi = chatApi;
    if (socket != null) _socket = socket;
    clearCache();
  }

  void clearCache() {
    _roomMessages.clear();
    _roomHasMore.clear();
    _roomLoadingOlder.clear();
    _markedReadIds.clear();
    for (final ctrl in _roomControllers.values) {
      if (!ctrl.isClosed) ctrl.close();
    }
    _roomControllers.clear();
  }

  /// Whether older historical messages may still exist for [roomId].
  bool hasMoreMessages(String roomId) => _roomHasMore[roomId] ?? true;

  /// Whether a historical page fetch is currently in flight for [roomId].
  bool isLoadingOlderMessages(String roomId) => _roomLoadingOlder[roomId] ?? false;

  List<ChatMessageModel> _mergeAndSortMessages(
    List<ChatMessageModel> existing,
    List<ChatMessageModel> incoming,
  ) {
    final Map<String, ChatMessageModel> byId = {};
    final List<ChatMessageModel> withoutId = [];
    for (final m in [...existing, ...incoming]) {
      if (m.id.isNotEmpty) {
        byId[m.id] = m;
      } else {
        withoutId.add(m);
      }
    }
    final merged = [...byId.values, ...withoutId];
    merged.sort((a, b) {
      final aMs = a.createdAt?.millisecondsSinceEpoch ?? 0;
      final bMs = b.createdAt?.millisecondsSinceEpoch ?? 0;
      if (aMs != bMs) return aMs.compareTo(bMs);
      return a.id.compareTo(b.id);
    });
    return merged;
  }

  /// Loads the next older page of messages using cursor-based pagination (`before`).
  /// Returns the number of newly prepended unique messages.
  Future<int> loadOlderMessages({
    required String communityId,
    required String currentUid,
    int limit = 50,
  }) async {
    if (communityId.isEmpty || currentUid.isEmpty) return 0;
    if (_roomLoadingOlder[communityId] == true) return 0;
    if (_roomHasMore[communityId] == false) return 0;

    final current = _roomMessages[communityId] ?? const [];
    if (current.isEmpty) return 0;

    final oldest = current.first;
    final cursor = oldest.createdAt != null
        ? oldest.createdAt!.toUtc().toIso8601String()
        : oldest.id;
    if (cursor.isEmpty) {
      _roomHasMore[communityId] = false;
      return 0;
    }

    _roomLoadingOlder[communityId] = true;
    try {
      final fetched = await _chatApi.getRoomMessages(
        communityId,
        before: cursor,
        limit: limit,
        currentUid: currentUid,
      );

      final beforeCount = (_roomMessages[communityId] ?? const []).length;
      final merged = _mergeAndSortMessages(
        _roomMessages[communityId] ?? const [],
        fetched,
      );
      final addedCount = merged.length - beforeCount;

      _roomMessages[communityId] = merged;
      if (fetched.length < limit || addedCount == 0) {
        _roomHasMore[communityId] = false;
      }

      final ctrl = _roomControllers[communityId];
      if (ctrl != null && !ctrl.isClosed) {
        ctrl.add(List<ChatMessageModel>.unmodifiable(merged));
      }
      return addedCount;
    } catch (e) {
      debugPrint('[CommunityRepository] loadOlderMessages error: $e');
      return 0;
    } finally {
      _roomLoadingOlder[communityId] = false;
    }
  }

  /// Real-time + REST stream of active activity group conversations for [uid].
  Stream<List<ActivityConversationSummary>> watchUserActivityConversations(
    String uid,
  ) {
    if (uid.isEmpty) return Stream.value(const []);

    late StreamController<List<ActivityConversationSummary>> controller;
    StreamSubscription<Map<String, dynamic>>? roomUpdSub;
    StreamSubscription<Map<String, dynamic>>? actUpdSub;
    bool disposed = false;
    List<ActivityConversationSummary> currentList = [];

    Future<void> loadRooms() async {
      try {
        final rooms = await _chatApi.listRooms();
        final list = rooms
            .where((r) => r.roomType == 'activity_group' && r.isActive)
            .map(ActivityConversationSummary.fromDto)
            .toList()
          ..sort((a, b) {
            final aMs = a.lastMessageTime?.millisecondsSinceEpoch ?? 0;
            final bMs = b.lastMessageTime?.millisecondsSinceEpoch ?? 0;
            return bMs.compareTo(aMs);
          });
        currentList = list;
        if (!disposed && !controller.isClosed) {
          controller.add(List.unmodifiable(list));
        }
      } catch (e) {
        debugPrint('[CommunityRepository] watchUserActivityConversations error: $e');
        if (!disposed && !controller.isClosed && currentList.isEmpty) {
          controller.add(const []);
        }
      }
    }

    controller = StreamController<List<ActivityConversationSummary>>(
      onListen: () {
        unawaited(_socket.connect());
        loadRooms();
        roomUpdSub = _socket.onRoomUpdated.listen((evt) {
          final roomId = evt['roomId']?.toString() ?? '';
          if (roomId.isEmpty) return;
          final idx = currentList.indexWhere((c) => c.id == roomId);
          if (idx == -1) {
            loadRooms();
            return;
          }
          final prev = currentList[idx];
          final updated = ActivityConversationSummary(
            id: prev.id,
            activityId: prev.activityId,
            title: prev.title,
            lastMessage: evt['lastMessageText']?.toString() ?? prev.lastMessage,
            lastMessageTime: DateTime.tryParse(
                  evt['lastMessageAt']?.toString() ?? '',
                )?.toLocal() ??
                DateTime.now(),
            participantCount: prev.participantCount,
            isActive: evt['isActive'] is bool ? evt['isActive'] as bool : prev.isActive,
            unreadCount: prev.unreadCount,
          );
          currentList = List.of(currentList)
            ..[idx] = updated
            ..removeWhere((c) => !c.isActive);
          currentList.sort((a, b) {
            final aMs = a.lastMessageTime?.millisecondsSinceEpoch ?? 0;
            final bMs = b.lastMessageTime?.millisecondsSinceEpoch ?? 0;
            return bMs.compareTo(aMs);
          });
          if (!disposed && !controller.isClosed) {
            controller.add(List.unmodifiable(currentList));
          }
        });
        actUpdSub = _socket.onActivityUpdated.listen((_) {
          if (!disposed) loadRooms();
        });
      },
      onCancel: () {
        disposed = true;
        roomUpdSub?.cancel();
        actUpdSub?.cancel();
        if (!controller.isClosed) controller.close();
      },
    );

    return controller.stream;
  }

  /// Real-time + REST stream of community or activity-group messages ordered oldest -> newest.
  Stream<List<ChatMessageModel>> watchCommunityMessages({
    String communityId = 'global',
    required String currentUid,
    int limit = 50,
    bool isActivityGroup = false,
  }) {
    if (communityId.isEmpty || currentUid.isEmpty) {
      return Stream.value(const []);
    }

    StreamSubscription<Map<String, dynamic>>? msgSub;
    StreamSubscription<Map<String, dynamic>>? receiptSub;
    StreamSubscription<Map<String, dynamic>>? pollSub;
    late StreamController<List<ChatMessageModel>> controller;
    bool disposed = false;

    void emitCurrent() {
      if (disposed || controller.isClosed) return;
      final list = _roomMessages[communityId] ?? const [];
      controller.add(List<ChatMessageModel>.unmodifiable(list));
    }

    controller = StreamController<List<ChatMessageModel>>(
      onListen: () {
        _roomControllers[communityId] = controller;
        unawaited(() async {
          await _socket.connect();
          unawaited(_socket.joinRoom(communityId));
          try {
            final fetched = await _chatApi.getRoomMessages(
              communityId,
              limit: limit,
              currentUid: currentUid,
            );
            // Merge rather than overwrite so live Socket.IO messages arriving
            // while REST history is in flight are never dropped.
            final existing = _roomMessages[communityId] ?? const [];
            _roomMessages[communityId] = _mergeAndSortMessages(existing, fetched);
            _roomHasMore[communityId] = fetched.length >= limit;
            emitCurrent();
          } catch (e) {
            debugPrint('[CommunityRepository] getRoomMessages error: $e');
            emitCurrent();
          }
        }());

        msgSub = _socket.onMessageNew.listen((raw) {
          final room = raw['roomId']?.toString() ?? '';
          if (room != communityId) return;
          final msg = ChatMessageModel.fromJson(raw, currentUid: currentUid);
          _upsertRoomMessage(
            communityId,
            msg,
            clientTempId: raw['clientTempId']?.toString(),
          );
          emitCurrent();
          if (!msg.isMe && msg.id.isNotEmpty && !msg.isSystem) {
            unawaited(_socket.emitDelivered(communityId, messageIds: [msg.id]));
          }
        });

        receiptSub = _socket.onReceiptUpdated.listen((raw) {
          final room = raw['roomId']?.toString() ?? '';
          final msgId = raw['messageId']?.toString() ?? '';
          if (room != communityId || msgId.isEmpty) return;
          final list = _roomMessages[communityId];
          if (list == null) return;
          final idx = list.indexWhere((m) => m.id == msgId);
          if (idx == -1) return;

          final statusRaw = raw['deliveryStatus']?.toString().toLowerCase();
          final nextStatus = statusRaw == 'read'
              ? ChatMessageDeliveryStatus.read
              : statusRaw == 'delivered'
                  ? ChatMessageDeliveryStatus.delivered
                  : ChatMessageDeliveryStatus.sent;

          final updated = list[idx].copyWith(
            explicitDeliveryStatus: nextStatus,
            deliveredToCount:
                (raw['deliveredToCount'] as num?)?.toInt() ??
                    list[idx].deliveredToCount,
            readByCount:
                (raw['readByCount'] as num?)?.toInt() ?? list[idx].readByCount,
          );
          _roomMessages[communityId] = List.of(list)..[idx] = updated;
          emitCurrent();
        });

        pollSub = _socket.onPollUpdated.listen((raw) {
          final room = raw['roomId']?.toString() ?? '';
          final msgId = raw['messageId']?.toString() ?? '';
          final summary = raw['votesSummary'];
          if (room != communityId || msgId.isEmpty || summary is! Map) return;
          final list = _roomMessages[communityId];
          if (list == null) return;
          final idx = list.indexWhere((m) => m.id == msgId);
          if (idx == -1) return;

          final nextPoll =
              ChatPollData.fromBackendPoll(Map<String, dynamic>.from(summary));
          _roomMessages[communityId] = List.of(list)
            ..[idx] = list[idx].copyWith(pollData: nextPoll);
          emitCurrent();
        });
      },
      onCancel: () {
        disposed = true;
        msgSub?.cancel();
        receiptSub?.cancel();
        pollSub?.cancel();
        if (identical(_roomControllers[communityId], controller)) {
          _roomControllers.remove(communityId);
        }
        unawaited(_socket.leaveRoom(communityId));
        if (!controller.isClosed) controller.close();
      },
    );

    return controller.stream;
  }

  void _upsertRoomMessage(
    String roomId,
    ChatMessageModel message, {
    String? clientTempId,
  }) {
    final list = List<ChatMessageModel>.from(_roomMessages[roomId] ?? const []);
    final effectiveTempId = (clientTempId != null && clientTempId.isNotEmpty)
        ? clientTempId
        : message.clientTempId;

    int matchIdx = -1;
    if (effectiveTempId != null && effectiveTempId.isNotEmpty) {
      matchIdx = list.indexWhere(
        (m) => m.id == effectiveTempId || m.clientTempId == effectiveTempId,
      );
    }
    if (matchIdx == -1 && message.id.isNotEmpty) {
      matchIdx = list.indexWhere((m) => m.id == message.id);
    }

    if (matchIdx != -1) {
      final prev = list[matchIdx];
      list[matchIdx] = message.copyWith(
        clientTempId: prev.clientTempId ?? effectiveTempId,
        replyToMessageId: message.replyToMessageId ?? prev.replyToMessageId,
        replyTo: message.replyTo ?? prev.replyTo,
      );
    } else {
      list.add(
        effectiveTempId != null && message.clientTempId == null
            ? message.copyWith(clientTempId: effectiveTempId)
            : message,
      );
    }

    // Ensure no duplicate server ID exists if an optimistic copy was also present.
    if (message.id.isNotEmpty && effectiveTempId != null && effectiveTempId.isNotEmpty) {
      final seen = <String>{};
      list.retainWhere((m) {
        if (m.id.isEmpty) return true;
        return seen.add(m.id);
      });
    }

    _roomMessages[roomId] = list;
    final ctrl = _roomControllers[roomId];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(List<ChatMessageModel>.unmodifiable(list));
    }
  }

  /// Send a community or activity-group text message via Socket.IO or REST fallback.
  Future<bool> sendCommunityMessage({
    String communityId = 'global',
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String text,
    String? replyToMessageId,
    ChatReplyPreview? replyTo,
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || communityId.isEmpty || senderId.isEmpty) {
      return false;
    }

    final now = DateTime.now();
    return _sendViaSocketOrRest(
      roomId: communityId,
      senderId: senderId,
      optimisticMessage: (tempId) => ChatMessageModel(
        id: tempId,
        clientTempId: tempId,
        roomId: communityId,
        senderId: senderId,
        sender: 'You',
        senderPhotoUrl: senderPhotoUrl,
        text: trimmed,
        time: ChatMessageModel.formatTimeLabel(now),
        isMe: true,
        createdAt: now,
        type: 'text',
        replyToMessageId: replyToMessageId ?? replyTo?.messageId,
        replyTo: replyTo,
        explicitDeliveryStatus: ChatMessageDeliveryStatus.sending,
      ),
      payload: {
        'type': 'text',
        'text': trimmed,
        if (replyToMessageId != null && replyToMessageId.isNotEmpty)
          'replyToMessageId': replyToMessageId,
        if (replyTo != null) 'replyTo': replyTo.toMap(),
      },
      restSender: (tempId) => _chatApi.sendMessage(
        roomId: communityId,
        type: 'text',
        clientTempId: tempId,
        text: trimmed,
        replyToMessageId: replyToMessageId ?? replyTo?.messageId,
        replyTo: replyTo,
        currentUid: senderId,
      ),
    );
  }

  /// System event pills are inserted server-side on Activity/Community joins & leaves.
  Future<bool> sendSystemMessage({
    required String communityId,
    required String actorId,
    required String text,
    String eventType = 'system_event',
    bool isActivityGroup = true,
  }) async =>
      true;

  /// Uploads chat photo (<=10MB) or video (<=25MB) via `POST /api/media/upload`.
  Future<ChatMediaUploadResult?> uploadChatMediaWithMeta({
    required String communityId,
    required dynamic mediaFile, // XFile
    bool isVideo = false,
  }) async {
    final List<int> bytes;
    try {
      final raw = await mediaFile.readAsBytes();
      bytes = List<int>.from(raw as Iterable);
    } catch (e) {
      debugPrint('[CommunityRepository] Error reading chat media bytes: $e');
      return null;
    }

    const maxImageBytes = 10 * 1024 * 1024;
    const maxVideoBytes = 25 * 1024 * 1024;
    if (!isVideo && bytes.length > maxImageBytes) {
      debugPrint('[CommunityRepository] Image exceeds 10MB limit.');
      return null;
    }
    if (isVideo && bytes.length > maxVideoBytes) {
      debugPrint('[CommunityRepository] Video exceeds 25MB limit.');
      return null;
    }

    try {
      final rawName = mediaFile.name?.toString() ?? '';
      return await _chatApi.uploadChatMedia(
        bytes: bytes,
        filename: rawName,
        isVideo: isVideo,
      );
    } catch (e) {
      debugPrint('[CommunityRepository] Media upload failed: $e');
      return null;
    }
  }

  Future<String?> uploadChatMedia({
    required String communityId,
    required dynamic mediaFile,
    bool isVideo = false,
  }) async {
    final res = await uploadChatMediaWithMeta(
      communityId: communityId,
      mediaFile: mediaFile,
      isVideo: isVideo,
    );
    return res?.url;
  }

  Future<String?> uploadChatImage({
    required String communityId,
    required dynamic imageFile,
  }) =>
      uploadChatMedia(communityId: communityId, mediaFile: imageFile, isVideo: false);

  /// Send an image message
  Future<bool> sendImageMessage({
    String communityId = 'global',
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String imageUrl,
    String? mediaAssetId,
    String? mediaMimeType,
    String? mediaName,
    String text = '📷 Photo',
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    return _sendViaSocketOrRest(
      roomId: communityId,
      senderId: senderId,
      payload: {
        'type': 'image',
        'text': text,
        'mediaUrl': imageUrl,
        if (mediaAssetId != null && mediaAssetId.isNotEmpty)
          'mediaAssetId': mediaAssetId,
        if (mediaMimeType != null && mediaMimeType.isNotEmpty)
          'mediaMimeType': mediaMimeType,
        if (mediaName != null && mediaName.isNotEmpty) 'mediaName': mediaName,
      },
      restSender: (tempId) => _chatApi.sendMessage(
        roomId: communityId,
        type: 'image',
        clientTempId: tempId,
        text: text,
        mediaAssetId: mediaAssetId,
        mediaUrl: imageUrl,
        mediaMimeType: mediaMimeType,
        mediaName: mediaName,
        currentUid: senderId,
      ),
    );
  }

  /// Send a video message
  Future<bool> sendVideoMessage({
    required String communityId,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String mediaUrl,
    String? mediaAssetId,
    String? mediaMimeType,
    String? mediaName,
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    const summaryText = '🎥 Video';
    return _sendViaSocketOrRest(
      roomId: communityId,
      senderId: senderId,
      payload: {
        'type': 'video',
        'text': summaryText,
        'mediaUrl': mediaUrl,
        'mediaMimeType': mediaMimeType ?? 'video/mp4',
        if (mediaAssetId != null && mediaAssetId.isNotEmpty)
          'mediaAssetId': mediaAssetId,
        if (mediaName != null && mediaName.isNotEmpty) 'mediaName': mediaName,
      },
      restSender: (tempId) => _chatApi.sendMessage(
        roomId: communityId,
        type: 'video',
        clientTempId: tempId,
        text: summaryText,
        mediaAssetId: mediaAssetId,
        mediaUrl: mediaUrl,
        mediaMimeType: mediaMimeType ?? 'video/mp4',
        mediaName: mediaName,
        currentUid: senderId,
      ),
    );
  }

  /// Send a location pin message
  Future<bool> sendLocationMessage({
    required String communityId,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required ChatLocationData location,
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    final summaryText = '📍 ${location.name}';
    return _sendViaSocketOrRest(
      roomId: communityId,
      senderId: senderId,
      payload: {
        'type': 'location',
        'text': summaryText,
        'location': location.toMap(),
      },
      restSender: (tempId) => _chatApi.sendMessage(
        roomId: communityId,
        type: 'location',
        clientTempId: tempId,
        text: summaryText,
        location: location,
        currentUid: senderId,
      ),
    );
  }

  /// Create an interactive voting poll message
  Future<bool> sendPollMessage({
    required String communityId,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String question,
    required List<String> options,
    bool allowMultiple = false,
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    final cleanQ = question.trim();
    final cleanOpts =
        options.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (cleanQ.isEmpty || cleanOpts.length < 2) return false;

    final pollBody = {
      'question': cleanQ,
      'allowMultiple': allowMultiple,
      'options': cleanOpts,
    };

    return _sendViaSocketOrRest(
      roomId: communityId,
      senderId: senderId,
      payload: {
        'type': 'poll',
        'text': '📊 $cleanQ',
        'poll': pollBody,
      },
      restSender: (tempId) => _chatApi.sendMessage(
        roomId: communityId,
        type: 'poll',
        clientTempId: tempId,
        text: '📊 $cleanQ',
        poll: pollBody,
        currentUid: senderId,
      ),
    );
  }

  Future<bool> _sendViaSocketOrRest({
    required String roomId,
    required String senderId,
    required Map<String, dynamic> payload,
    required Future<ChatMessageModel?> Function(String tempId) restSender,
    ChatMessageModel Function(String tempId)? optimisticMessage,
  }) async {
    final tempId = 'tmp_${DateTime.now().microsecondsSinceEpoch}';
    if (optimisticMessage != null) {
      _upsertRoomMessage(
        roomId,
        optimisticMessage(tempId),
        clientTempId: tempId,
      );
    }
    try {
      if (_socket.isConnected) {
        final ack = await _socket.sendMessage(
          roomId: roomId,
          payload: {
            'clientTempId': tempId,
            ...payload,
          },
        );
        if (ack != null && ack['success'] == true && ack['message'] is Map) {
          final saved = ChatMessageModel.fromJson(
            Map<String, dynamic>.from(ack['message'] as Map),
            currentUid: senderId,
          );
          _upsertRoomMessage(roomId, saved, clientTempId: tempId);
          return true;
        }
      }

      final saved = await restSender(tempId);
      if (saved != null) {
        _upsertRoomMessage(roomId, saved, clientTempId: tempId);
        return true;
      }
      _removeOptimisticMessage(roomId, tempId);
      return false;
    } catch (e) {
      debugPrint('[CommunityRepository] send error: $e');
      _removeOptimisticMessage(roomId, tempId);
      return false;
    }
  }

  void _removeOptimisticMessage(String roomId, String tempId) {
    final list = _roomMessages[roomId];
    if (list == null) return;
    final next = list.where((m) => m.id != tempId && m.clientTempId != tempId).toList();
    if (next.length == list.length) return;
    _roomMessages[roomId] = next;
    final ctrl = _roomControllers[roomId];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(List<ChatMessageModel>.unmodifiable(next));
    }
  }

  /// Vote or toggle a poll option via Socket.IO or REST.
  Future<bool> voteOnPoll({
    required String communityId,
    required String messageId,
    required String uid,
    required String optionId,
    bool isActivityGroup = false,
  }) async {
    if (communityId.isEmpty || messageId.isEmpty || uid.isEmpty) return false;
    try {
      ChatPollData? updatedPoll;
      if (_socket.isConnected) {
        final ack = await _socket.emitPollVote(
          messageId: messageId,
          optionId: optionId,
        );
        if (ack != null && ack['success'] == true && ack['poll'] is Map) {
          updatedPoll = ChatPollData.fromBackendPoll(
            Map<String, dynamic>.from(ack['poll'] as Map),
          );
        }
      }
      updatedPoll ??= await _chatApi.votePoll(
        messageId: messageId,
        optionId: optionId,
      );
      if (updatedPoll != null) {
        final list = _roomMessages[communityId];
        if (list != null) {
          final idx = list.indexWhere((m) => m.id == messageId);
          if (idx != -1) {
            _roomMessages[communityId] = List.of(list)
              ..[idx] = list[idx].copyWith(pollData: updatedPoll);
            final ctrl = _roomControllers[communityId];
            if (ctrl != null && !ctrl.isClosed) {
              ctrl.add(List<ChatMessageModel>.unmodifiable(_roomMessages[communityId]!));
            }
          }
        }
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('[CommunityRepository] voteOnPoll error: $e');
      return false;
    }
  }

  /// Marks visible messages from other users as read via Socket.IO / REST.
  Future<void> markMessagesDeliveredAndRead({
    required String communityId,
    required String uid,
    required List<ChatMessageModel> messages,
    bool isActivityGroup = false,
  }) async {
    if (communityId.isEmpty || uid.isEmpty || messages.isEmpty) return;

    final pendingIds = <String>[];
    for (final msg in messages) {
      if (msg.id.isEmpty || msg.isSystem) continue;
      if (msg.senderId == uid) continue;
      if (msg.readBy.contains(uid)) continue;
      if (_markedReadIds.contains('$communityId:${msg.id}')) continue;
      pendingIds.add(msg.id);
    }
    if (pendingIds.isEmpty) return;

    for (final id in pendingIds) {
      _markedReadIds.add('$communityId:$id');
    }

    try {
      if (_socket.isConnected) {
        final ack = await _socket.emitRead(communityId, messageIds: pendingIds);
        if (ack != null && ack['success'] == true) return;
      }
      await _chatApi.markRead(roomId: communityId, messageIds: pendingIds);
    } catch (e) {
      debugPrint('[CommunityRepository] markMessagesDeliveredAndRead error: $e');
    }
  }

  /// Stream of user's joined communities from REST `GET /api/communities`.
  Stream<List<String>> watchJoinedCommunityIds(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return Stream.fromFuture(() async {
      await CommunitiesController.instance.loadCommunities();
      return CommunitiesController.instance.joinedCommunities
          .map((c) => c.id)
          .toList();
    }());
  }

  /// Join a community via `POST /api/communities/:communityId/join`.
  Future<bool> joinCommunity({
    required String communityId,
    required String uid,
    required String userName,
    String? userPhotoUrl,
    required String communityTitle,
  }) async {
    if (uid.isEmpty || communityId.isEmpty) return false;
    return CommunitiesController.instance.joinCommunity(communityId);
  }

  /// Leave a community via `POST /api/communities/:communityId/leave`.
  Future<bool> leaveCommunity({
    required String communityId,
    required String uid,
  }) async {
    if (uid.isEmpty || communityId.isEmpty) return false;
    return CommunitiesController.instance.leaveCommunity(communityId);
  }
}
