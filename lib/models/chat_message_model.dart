enum ChatMessageDeliveryStatus {
  sending, // subtle animated clock/pending indicator
  sent, // single grey tick
  delivered, // double grey tick
  read, // double blue tick
}

/// Minimal quoted-message metadata attached to replies.
class ChatReplyPreview {
  final String messageId;
  final String senderId;
  final String senderName;
  final String text;
  final String type; // 'text' | 'image' | 'video' | 'location' | 'poll'
  final String? mediaUrl;

  const ChatReplyPreview({
    required this.messageId,
    this.senderId = '',
    required this.senderName,
    required this.text,
    this.type = 'text',
    this.mediaUrl,
  });

  bool get isImage => type == 'image' || (mediaUrl != null && mediaUrl!.isNotEmpty && type != 'video');
  bool get isLocation => type == 'location';
  bool get isPoll => type == 'poll';

  String get displayText {
    final trimmed = text.trim();
    if (trimmed.isNotEmpty) return trimmed;
    switch (type) {
      case 'image':
        return 'Photo';
      case 'video':
        return 'Video';
      case 'location':
        return 'Location';
      case 'poll':
        return 'Poll';
      default:
        return 'Message unavailable';
    }
  }

  factory ChatReplyPreview.fromMessage(ChatMessageModel msg) {
    return ChatReplyPreview(
      messageId: msg.id,
      senderId: msg.senderId,
      senderName: msg.isMe ? 'You' : msg.sender,
      text: msg.isPoll
          ? (msg.pollData?.question ?? msg.text)
          : msg.isLocation
              ? (msg.locationData?.name ?? msg.text)
              : msg.text,
      type: msg.type,
      mediaUrl: msg.isImage ? (msg.mediaUrl ?? msg.imageUrl) : null,
    );
  }

  factory ChatReplyPreview.fromMap(Map<String, dynamic> map) {
    return ChatReplyPreview(
      messageId: (map['messageId'] ?? map['id'] ?? '').toString(),
      senderId: (map['senderId'] ?? '').toString(),
      senderName: (map['senderName'] ?? map['sender'] ?? 'User').toString(),
      text: (map['text'] ?? '').toString(),
      type: (map['type'] ?? map['msgType'] ?? 'text').toString(),
      mediaUrl: (map['mediaUrl'] ?? map['imageUrl'])?.toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'messageId': messageId,
      if (senderId.isNotEmpty) 'senderId': senderId,
      'senderName': senderName,
      'text': text,
      'type': type,
      if (mediaUrl != null && mediaUrl!.isNotEmpty) 'mediaUrl': mediaUrl,
    };
  }
}

class ChatLocationData {
  final double latitude;
  final double longitude;
  final String name;
  final String address;

  const ChatLocationData({
    required this.latitude,
    required this.longitude,
    this.name = 'Shared Location',
    this.address = '',
  });

  factory ChatLocationData.fromMap(Map<String, dynamic> map) {
    return ChatLocationData(
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      name: (map['name'] as String?)?.trim().isNotEmpty == true
          ? (map['name'] as String).trim()
          : 'Shared Location',
      address: (map['address'] as String?)?.trim() ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'name': name,
      'address': address,
    };
  }
}

class ChatPollOption {
  final String id;
  final String text;

  const ChatPollOption({
    required this.id,
    required this.text,
  });

  factory ChatPollOption.fromMap(Map<String, dynamic> map, {int index = 0}) {
    return ChatPollOption(
      id: (map['id'] as String?)?.trim().isNotEmpty == true
          ? (map['id'] as String).trim()
          : 'opt_$index',
      text: (map['text'] as String?)?.trim() ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'text': text,
    };
  }
}

class ChatPollData {
  final String question;
  final List<ChatPollOption> options;
  final Map<String, List<String>> votes; // uid -> selected optionIds
  final bool allowMultiple;

  const ChatPollData({
    required this.question,
    required this.options,
    this.votes = const {},
    this.allowMultiple = false,
  });

  int get totalVoters => votes.entries.where((e) => e.value.isNotEmpty).length;

  int votesForOption(String optionId) {
    int count = 0;
    for (final list in votes.values) {
      if (list.contains(optionId)) count++;
    }
    return count;
  }

  bool hasVoted(String uid, String optionId) {
    final userVotes = votes[uid];
    return userVotes != null && userVotes.contains(optionId);
  }

  /// Parses backend `poll` / `votesSummary` payload (`question`, `allowMultiple`, `options: [{id, text, voterIds}]`).
  factory ChatPollData.fromBackendPoll(Map<String, dynamic> data) {
    final rawOptions = data['options'];
    final List<ChatPollOption> parsedOptions = [];
    final Map<String, List<String>> parsedVotes = {};

    if (rawOptions is List) {
      for (int i = 0; i < rawOptions.length; i++) {
        final item = rawOptions[i];
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final opt = ChatPollOption.fromMap(map, index: i);
          parsedOptions.add(opt);
          final rawVoters = map['voterIds'];
          if (rawVoters is List) {
            for (final v in rawVoters) {
              final uid = v.toString().trim();
              if (uid.isNotEmpty) {
                parsedVotes.putIfAbsent(uid, () => []).add(opt.id);
              }
            }
          }
        } else if (item is String && item.trim().isNotEmpty) {
          parsedOptions.add(ChatPollOption(id: 'opt_$i', text: item.trim()));
        }
      }
    }

    return ChatPollData(
      question: (data['question'] as String?)?.trim() ?? 'Poll',
      options: parsedOptions,
      votes: parsedVotes,
      allowMultiple: data['allowMultiple'] == true,
    );
  }

  factory ChatPollData.fromMap(Map<String, dynamic> data) {
    if (data['options'] is List) {
      return ChatPollData.fromBackendPoll(data);
    }

    final rawOptions = data['pollOptions'];
    final List<ChatPollOption> parsedOptions = [];
    if (rawOptions is List) {
      for (int i = 0; i < rawOptions.length; i++) {
        final item = rawOptions[i];
        if (item is Map) {
          parsedOptions.add(
            ChatPollOption.fromMap(Map<String, dynamic>.from(item), index: i),
          );
        } else if (item is String && item.trim().isNotEmpty) {
          parsedOptions.add(ChatPollOption(id: 'opt_$i', text: item.trim()));
        }
      }
    }

    final Map<String, List<String>> parsedVotes = {};
    final rawVotes = data['pollVotes'];
    if (rawVotes is Map) {
      rawVotes.forEach((key, value) {
        final uid = key.toString();
        if (value is List) {
          parsedVotes[uid] =
              value.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
        } else if (value is String && value.isNotEmpty) {
          parsedVotes[uid] = [value];
        }
      });
    }

    return ChatPollData(
      question: (data['pollQuestion'] as String?)?.trim() ??
          (data['text'] as String?) ??
          'Poll',
      options: parsedOptions,
      votes: parsedVotes,
      allowMultiple: data['allowMultiple'] == true,
    );
  }
}

class ChatMessageModel {
  final String id;
  final String? clientTempId;
  final String roomId;
  final String senderId;
  final String sender;
  final String? senderPhotoUrl;
  final String text;
  final String time;
  final bool isMe;
  final DateTime? createdAt;
  final String type; // 'text' | 'image' | 'video' | 'location' | 'poll' | 'system'
  final String? eventType;
  final String? imageUrl;
  final String? mediaAssetId;
  final String? mediaUrl;
  final String? mediaMimeType;
  final String? mediaName;
  final ChatLocationData? locationData;
  final ChatPollData? pollData;
  final String? replyToMessageId;
  final ChatReplyPreview? replyTo;
  final List<String> deliveredTo;
  final List<String> readBy;
  final ChatMessageDeliveryStatus? explicitDeliveryStatus;
  final int deliveredToCount;
  final int readByCount;

  const ChatMessageModel({
    required this.id,
    this.clientTempId,
    this.roomId = '',
    this.senderId = '',
    required this.sender,
    this.senderPhotoUrl,
    required this.text,
    required this.time,
    required this.isMe,
    this.createdAt,
    this.type = 'text',
    this.eventType,
    this.imageUrl,
    this.mediaAssetId,
    this.mediaUrl,
    this.mediaMimeType,
    this.mediaName,
    this.locationData,
    this.pollData,
    this.replyToMessageId,
    this.replyTo,
    this.deliveredTo = const [],
    this.readBy = const [],
    this.explicitDeliveryStatus,
    this.deliveredToCount = 0,
    this.readByCount = 0,
  });

  bool get isSending => explicitDeliveryStatus == ChatMessageDeliveryStatus.sending;

  bool get isSystem => type == 'system';
  bool get isImage =>
      type == 'image' ||
      (imageUrl != null && imageUrl!.isNotEmpty && type != 'video');
  bool get isVideo => type == 'video';
  bool get isLocation => type == 'location' && locationData != null;
  bool get isPoll => type == 'poll' && pollData != null;

  /// Resolves WhatsApp-style tick status for the sender's messages
  ChatMessageDeliveryStatus get deliveryStatus {
    if (explicitDeliveryStatus == ChatMessageDeliveryStatus.sending) {
      return ChatMessageDeliveryStatus.sending;
    }
    final othersRead = readBy.any((uid) => uid.isNotEmpty && uid != senderId);
    if (othersRead || readByCount > 0 || explicitDeliveryStatus == ChatMessageDeliveryStatus.read) {
      return ChatMessageDeliveryStatus.read;
    }
    final othersDelivered =
        deliveredTo.any((uid) => uid.isNotEmpty && uid != senderId);
    if (othersDelivered ||
        deliveredToCount > 0 ||
        explicitDeliveryStatus == ChatMessageDeliveryStatus.delivered) {
      return ChatMessageDeliveryStatus.delivered;
    }
    return explicitDeliveryStatus ?? ChatMessageDeliveryStatus.sent;
  }

  static ChatMessageDeliveryStatus? _parseDeliveryStatus(dynamic raw) {
    switch (raw?.toString().trim().toLowerCase()) {
      case 'sending':
        return ChatMessageDeliveryStatus.sending;
      case 'read':
        return ChatMessageDeliveryStatus.read;
      case 'delivered':
        return ChatMessageDeliveryStatus.delivered;
      case 'sent':
        return ChatMessageDeliveryStatus.sent;
      default:
        return null;
    }
  }

  static DateTime _parseCreatedAt(dynamic raw) {
    if (raw is DateTime) return raw.toLocal();
    if (raw is num) {
      return DateTime.fromMillisecondsSinceEpoch(raw.toInt()).toLocal();
    }
    if (raw is String && raw.isNotEmpty) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed.toLocal();
    }
    return DateTime.now();
  }

  static String formatTimeLabel(DateTime dt) {
    final local = dt.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  factory ChatMessageModel.fromJson(
    Map<String, dynamic> data, {
    String currentUid = '',
    String idOverride = '',
  }) {
    final String id = idOverride.isNotEmpty
        ? idOverride
        : (data['id']?.toString() ?? '');
    final String roomId = (data['roomId'] ?? '').toString();
    final String senderId = (data['senderId'] ?? '').toString();
    final String senderName =
        (data['senderName'] ?? data['sender'] ?? 'User').toString();
    final String text = (data['text'] ?? '').toString();
    final String? photoUrl = data['senderPhotoUrl']?.toString();
    final String? mediaUrl =
        (data['mediaUrl'] ?? data['imageUrl'])?.toString();
    final String msgType = (data['msgType'] ??
            data['type'] ??
            (mediaUrl != null && mediaUrl.isNotEmpty ? 'image' : 'text'))
        .toString();
    final String? imageUrl = msgType == 'image'
        ? (data['imageUrl']?.toString() ?? mediaUrl)
        : data['imageUrl']?.toString();

    final createdDateTime = _parseCreatedAt(data['createdAt']);
    final timeStr = formatTimeLabel(createdDateTime);

    ChatLocationData? locationData;
    if (msgType == 'location' && data['location'] is Map) {
      locationData = ChatLocationData.fromMap(
        Map<String, dynamic>.from(data['location'] as Map),
      );
    }

    ChatPollData? pollData;
    if (data['poll'] is Map) {
      pollData = ChatPollData.fromBackendPoll(
        Map<String, dynamic>.from(data['poll'] as Map),
      );
    } else if (msgType == 'poll' || data['pollOptions'] is List) {
      pollData = ChatPollData.fromMap(data);
    }

    final deliveredList = data['deliveredTo'] is List
        ? (data['deliveredTo'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final readList = data['readBy'] is List
        ? (data['readBy'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    ChatReplyPreview? replyTo;
    String? replyToMessageId = data['replyToMessageId']?.toString();
    if (data['replyTo'] is Map) {
      replyTo = ChatReplyPreview.fromMap(
        Map<String, dynamic>.from(data['replyTo'] as Map),
      );
      replyToMessageId ??= replyTo.messageId.isNotEmpty ? replyTo.messageId : null;
    } else if (replyToMessageId != null && replyToMessageId.isEmpty) {
      replyToMessageId = null;
    }

    final bool isSenderMe =
        currentUid.isNotEmpty && senderId.isNotEmpty && senderId == currentUid;

    return ChatMessageModel(
      id: id,
      clientTempId: data['clientTempId']?.toString(),
      roomId: roomId,
      senderId: senderId,
      sender: isSenderMe ? 'You' : senderName,
      senderPhotoUrl: photoUrl,
      text: text,
      time: timeStr,
      isMe: isSenderMe,
      createdAt: createdDateTime,
      type: msgType,
      eventType: data['eventType']?.toString(),
      imageUrl: imageUrl,
      mediaAssetId: data['mediaAssetId']?.toString(),
      mediaUrl: mediaUrl,
      mediaMimeType: data['mediaMimeType']?.toString(),
      mediaName: data['mediaName']?.toString(),
      locationData: locationData,
      pollData: pollData,
      replyToMessageId: replyToMessageId,
      replyTo: replyTo,
      deliveredTo: deliveredList,
      readBy: readList,
      explicitDeliveryStatus: _parseDeliveryStatus(data['deliveryStatus']),
      deliveredToCount: (data['deliveredToCount'] as num?)?.toInt() ?? 0,
      readByCount: (data['readByCount'] as num?)?.toInt() ?? 0,
    );
  }

  factory ChatMessageModel.fromMap(
    Map<String, dynamic> data,
    String currentUid, {
    String id = '',
  }) {
    return ChatMessageModel.fromJson(
      data,
      currentUid: currentUid,
      idOverride: id,
    );
  }

  ChatMessageModel copyWith({
    String? id,
    String? clientTempId,
    ChatPollData? pollData,
    String? replyToMessageId,
    ChatReplyPreview? replyTo,
    List<String>? deliveredTo,
    List<String>? readBy,
    ChatMessageDeliveryStatus? explicitDeliveryStatus,
    int? deliveredToCount,
    int? readByCount,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      clientTempId: clientTempId ?? this.clientTempId,
      roomId: roomId,
      senderId: senderId,
      sender: sender,
      senderPhotoUrl: senderPhotoUrl,
      text: text,
      time: time,
      isMe: isMe,
      createdAt: createdAt,
      type: type,
      eventType: eventType,
      imageUrl: imageUrl,
      mediaAssetId: mediaAssetId,
      mediaUrl: mediaUrl,
      mediaMimeType: mediaMimeType,
      mediaName: mediaName,
      locationData: locationData,
      pollData: pollData ?? this.pollData,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyTo: replyTo ?? this.replyTo,
      deliveredTo: deliveredTo ?? this.deliveredTo,
      readBy: readBy ?? this.readBy,
      explicitDeliveryStatus: explicitDeliveryStatus ?? this.explicitDeliveryStatus,
      deliveredToCount: deliveredToCount ?? this.deliveredToCount,
      readByCount: readByCount ?? this.readByCount,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id.isNotEmpty) 'id': id,
      if (clientTempId != null && clientTempId!.isNotEmpty)
        'clientTempId': clientTempId,
      if (roomId.isNotEmpty) 'roomId': roomId,
      'senderId': senderId,
      'senderName': sender,
      'senderPhotoUrl': senderPhotoUrl,
      'text': text,
      'type': type,
      if (eventType != null) 'eventType': eventType,
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (mediaAssetId != null) 'mediaAssetId': mediaAssetId,
      if (mediaUrl != null) 'mediaUrl': mediaUrl,
      if (mediaMimeType != null) 'mediaMimeType': mediaMimeType,
      if (mediaName != null) 'mediaName': mediaName,
      if (locationData != null) 'location': locationData!.toMap(),
      if (pollData != null)
        'poll': {
          'question': pollData!.question,
          'allowMultiple': pollData!.allowMultiple,
          'options': pollData!.options.map((o) => o.text).toList(),
        },
      if (replyToMessageId != null && replyToMessageId!.isNotEmpty)
        'replyToMessageId': replyToMessageId,
      if (replyTo != null) 'replyTo': replyTo!.toMap(),
      'deliveredTo': deliveredTo,
      'readBy': readBy,
      if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
    };
  }
}
