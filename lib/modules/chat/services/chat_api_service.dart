import '../../../core/network/api_client.dart';
import '../../../models/chat_message_model.dart';

class ChatRoomSummaryDto {
  final String id;
  final String roomType; // 'activity_group' | 'community'
  final String? activityId;
  final String? communityId;
  final String title;
  final String lastMessageText;
  final DateTime? lastMessageAt;
  final bool isActive;
  final int unreadCount;
  final String? sportCategory;
  final String? avatarInitials;
  final String? iconKey;
  final String? iconColorHex;
  final String? iconBgHex;

  const ChatRoomSummaryDto({
    required this.id,
    required this.roomType,
    this.activityId,
    this.communityId,
    required this.title,
    this.lastMessageText = '',
    this.lastMessageAt,
    this.isActive = true,
    this.unreadCount = 0,
    this.sportCategory,
    this.avatarInitials,
    this.iconKey,
    this.iconColorHex,
    this.iconBgHex,
  });

  factory ChatRoomSummaryDto.fromJson(Map<String, dynamic> json) {
    final rawTime = json['lastMessageAt'] ?? json['createdAt'];
    DateTime? parsedTime;
    if (rawTime is String && rawTime.isNotEmpty) {
      parsedTime = DateTime.tryParse(rawTime)?.toLocal();
    } else if (rawTime is num) {
      parsedTime =
          DateTime.fromMillisecondsSinceEpoch(rawTime.toInt()).toLocal();
    }

    return ChatRoomSummaryDto(
      id: (json['id'] ?? '').toString(),
      roomType: (json['roomType'] ?? 'activity_group').toString(),
      activityId: json['activityId']?.toString(),
      communityId: json['communityId']?.toString(),
      title: (json['title'] ?? 'Chat').toString(),
      lastMessageText: (json['lastMessageText'] ?? '').toString(),
      lastMessageAt: parsedTime,
      isActive: json['isActive'] == true || json['isActive'] == 1,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      sportCategory: json['sportCategory']?.toString(),
      avatarInitials: json['avatarInitials']?.toString(),
      iconKey: json['iconKey']?.toString(),
      iconColorHex: json['iconColorHex']?.toString(),
      iconBgHex: json['iconBgHex']?.toString(),
    );
  }
}

class ChatMediaUploadResult {
  final String mediaId;
  final String url;
  final String? mimeType;
  final int sizeBytes;
  final String purpose;

  const ChatMediaUploadResult({
    required this.mediaId,
    required this.url,
    this.mimeType,
    this.sizeBytes = 0,
    required this.purpose,
  });
}

/// REST client for `/api/chat/*` and `/api/media/upload` (`chat_image` / `chat_video`).
class ChatApiService {
  final ApiClient _client;

  ChatApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<List<ChatRoomSummaryDto>> listRooms() async {
    final data = await _client.get('/api/chat/rooms', requiresAuth: true);
    final raw = data['rooms'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => ChatRoomSummaryDto.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<ChatMessageModel>> getRoomMessages(
    String roomId, {
    String? before,
    int limit = 50,
    String currentUid = '',
  }) async {
    final data = await _client.get(
      '/api/chat/rooms/${Uri.encodeComponent(roomId)}/messages',
      query: {
        if (before != null && before.isNotEmpty) 'before': before,
        'limit': limit,
      },
      requiresAuth: true,
    );
    final raw = data['messages'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (m) => ChatMessageModel.fromJson(
            Map<String, dynamic>.from(m),
            currentUid: currentUid,
          ),
        )
        .toList();
  }

  Future<ChatMessageModel?> sendMessage({
    required String roomId,
    String type = 'text',
    String? clientTempId,
    String text = '',
    String? mediaAssetId,
    String? mediaUrl,
    String? mediaMimeType,
    String? mediaName,
    ChatLocationData? location,
    Map<String, dynamic>? poll,
    String? replyToMessageId,
    ChatReplyPreview? replyTo,
    String currentUid = '',
  }) async {
    final body = <String, dynamic>{
      'type': type,
      if (clientTempId != null && clientTempId.isNotEmpty)
        'clientTempId': clientTempId,
      if (text.isNotEmpty) 'text': text,
      if (mediaAssetId != null && mediaAssetId.isNotEmpty)
        'mediaAssetId': mediaAssetId,
      if (mediaUrl != null && mediaUrl.isNotEmpty) 'mediaUrl': mediaUrl,
      if (mediaMimeType != null && mediaMimeType.isNotEmpty)
        'mediaMimeType': mediaMimeType,
      if (mediaName != null && mediaName.isNotEmpty) 'mediaName': mediaName,
      if (location != null) 'location': location.toMap(),
      'poll': ?poll,
      if (replyToMessageId != null && replyToMessageId.isNotEmpty)
        'replyToMessageId': replyToMessageId,
      if (replyTo != null) 'replyTo': replyTo.toMap(),
    };

    final data = await _client.post(
      '/api/chat/rooms/${Uri.encodeComponent(roomId)}/messages',
      requiresAuth: true,
      body: body,
    );
    final rawMsg = data['message'];
    if (rawMsg is! Map) return null;
    return ChatMessageModel.fromJson(
      Map<String, dynamic>.from(rawMsg),
      currentUid: currentUid,
    );
  }

  Future<List<Map<String, dynamic>>> markRead({
    required String roomId,
    List<String> messageIds = const [],
  }) async {
    final data = await _client.post(
      '/api/chat/rooms/${Uri.encodeComponent(roomId)}/read',
      requiresAuth: true,
      body: {
        if (messageIds.isNotEmpty) 'messageIds': messageIds,
      },
    );
    final raw = data['updates'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<ChatPollData?> votePoll({
    required String messageId,
    required String optionId,
  }) async {
    final data = await _client.post(
      '/api/chat/polls/${Uri.encodeComponent(messageId)}/vote',
      requiresAuth: true,
      body: {'optionId': optionId},
    );
    final rawPoll = data['poll'];
    if (rawPoll is! Map) return null;
    return ChatPollData.fromBackendPoll(Map<String, dynamic>.from(rawPoll));
  }

  Future<ChatMediaUploadResult?> uploadChatMedia({
    required List<int> bytes,
    required String filename,
    required bool isVideo,
  }) async {
    final purpose = isVideo ? 'chat_video' : 'chat_image';
    final cleanName =
        filename.trim().isNotEmpty ? filename.trim() : (isVideo ? 'video.mp4' : 'photo.jpg');

    final data = await _client.postMultipart(
      '/api/media/upload',
      fileField: 'file',
      fileBytes: bytes,
      filename: cleanName,
      fields: {'purpose': purpose},
      requiresAuth: true,
    );

    final url = (data['url'] ?? data['publicUrl'])?.toString() ?? '';
    if (url.isEmpty) return null;

    return ChatMediaUploadResult(
      mediaId: (data['mediaId'] ?? '').toString(),
      url: url,
      mimeType: data['mimeType']?.toString(),
      sizeBytes: (data['sizeBytes'] as num?)?.toInt() ?? bytes.length,
      purpose: (data['purpose'] ?? purpose).toString(),
    );
  }
}
