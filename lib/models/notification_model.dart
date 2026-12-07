import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationTypes {
  static const String joinRequest = 'join_request';
  static const String requestAccepted = 'request_accepted';
  static const String requestRejected = 'request_rejected';
  static const String activityUpdated = 'activity_updated';
  static const String activityCancelled = 'activity_cancelled';
  static const String newActivity = 'new_activity';
  static const String chatMessage = 'chat_message';
  static const String communityChat = 'community_chat';
  static const String broadcast = 'broadcast';
  static const String general = 'general';
}

class NotificationModel {
  final String id;
  final String recipientId;
  final String type;
  final String title;
  final String body;
  final DateTime? createdAt;
  final bool isRead;
  final String? relatedActivityId;
  final String? relatedCommunityId;
  final String? relatedUserId;
  final String? relatedChatRoomId;
  final String? chatRoomTitle;
  final bool isActivityGroup;
  final String? actionType;
  final String? senderId;
  final String? senderName;
  final String? senderPhotoUrl;
  final String? requestStatus; // 'PENDING', 'APPROVED', 'DECLINED'
  final String? eventKey;
  final int messageCount;

  const NotificationModel({
    required this.id,
    required this.recipientId,
    required this.type,
    required this.title,
    required this.body,
    this.createdAt,
    this.isRead = false,
    this.relatedActivityId,
    this.relatedCommunityId,
    this.relatedUserId,
    this.relatedChatRoomId,
    this.chatRoomTitle,
    this.isActivityGroup = false,
    this.actionType,
    this.senderId,
    this.senderName,
    this.senderPhotoUrl,
    this.requestStatus,
    this.eventKey,
    this.messageCount = 1,
  });

  bool get isChatNotification =>
      type == NotificationTypes.chatMessage ||
      type == NotificationTypes.communityChat;

  String? get effectiveChatRoomId {
    if (relatedChatRoomId != null && relatedChatRoomId!.isNotEmpty) {
      return relatedChatRoomId;
    }
    if (type == NotificationTypes.chatMessage &&
        relatedActivityId != null &&
        relatedActivityId!.isNotEmpty) {
      return relatedActivityId;
    }
    if (relatedCommunityId != null && relatedCommunityId!.isNotEmpty) {
      return relatedCommunityId;
    }
    return null;
  }

  String get deduplicationKey =>
      (eventKey != null && eventKey!.isNotEmpty) ? eventKey! : id;

  static DateTime? _parseTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is num) return DateTime.fromMillisecondsSinceEpoch(raw.toInt());
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    return null;
  }

  static String? _asNonEmptyString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  factory NotificationModel.fromMap(
    Map<String, dynamic> data, {
    String id = '',
  }) {
    final parsedType = _asNonEmptyString(data['type']) ?? NotificationTypes.general;
    final rawIsGroup = data['isActivityGroup'];
    final bool resolvedIsGroup = rawIsGroup is bool
        ? rawIsGroup
        : parsedType == NotificationTypes.chatMessage;
    final rawCount = data['messageCount'];
    final int count = rawCount is num ? rawCount.toInt().clamp(1, 9999) : 1;

    return NotificationModel(
      id: id.isNotEmpty ? id : (_asNonEmptyString(data['id']) ?? ''),
      recipientId: _asNonEmptyString(data['recipientId']) ?? '',
      type: parsedType,
      title: data['title']?.toString() ?? '',
      body: data['body']?.toString() ?? '',
      createdAt: _parseTimestamp(data['createdAt']),
      isRead: data['isRead'] == true,
      relatedActivityId: _asNonEmptyString(data['relatedActivityId']),
      relatedCommunityId: _asNonEmptyString(data['relatedCommunityId']),
      relatedUserId: _asNonEmptyString(data['relatedUserId']),
      relatedChatRoomId: _asNonEmptyString(data['relatedChatRoomId']),
      chatRoomTitle: _asNonEmptyString(data['chatRoomTitle']),
      isActivityGroup: resolvedIsGroup,
      actionType: _asNonEmptyString(data['actionType']),
      senderId: _asNonEmptyString(data['senderId']),
      senderName: _asNonEmptyString(data['senderName']),
      senderPhotoUrl: _asNonEmptyString(data['senderPhotoUrl']),
      requestStatus: _asNonEmptyString(data['requestStatus']),
      eventKey: _asNonEmptyString(data['eventKey']),
      messageCount: count,
    );
  }

  factory NotificationModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return NotificationModel.fromMap(doc.data() ?? {}, id: doc.id);
  }

  Map<String, dynamic> toFirestore() {
    return {
      'recipientId': recipientId,
      'type': type,
      'title': title,
      'body': body,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
      'isRead': isRead,
      'relatedActivityId': relatedActivityId,
      'relatedCommunityId': relatedCommunityId,
      'relatedUserId': relatedUserId,
      if (relatedChatRoomId != null) 'relatedChatRoomId': relatedChatRoomId,
      if (chatRoomTitle != null) 'chatRoomTitle': chatRoomTitle,
      if (isChatNotification || isActivityGroup) 'isActivityGroup': isActivityGroup,
      'actionType': actionType,
      'senderId': senderId,
      'senderName': senderName,
      'senderPhotoUrl': senderPhotoUrl,
      'requestStatus': requestStatus,
      if (eventKey != null) 'eventKey': eventKey,
      if (messageCount > 1) 'messageCount': messageCount,
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'recipientId': recipientId,
      'type': type,
      'title': title,
      'body': body,
      'createdAt': createdAt?.toIso8601String(),
      'isRead': isRead,
      'relatedActivityId': relatedActivityId,
      'relatedCommunityId': relatedCommunityId,
      'relatedUserId': relatedUserId,
      'relatedChatRoomId': relatedChatRoomId,
      'chatRoomTitle': chatRoomTitle,
      'isActivityGroup': isActivityGroup,
      'actionType': actionType,
      'senderId': senderId,
      'senderName': senderName,
      'senderPhotoUrl': senderPhotoUrl,
      'requestStatus': requestStatus,
      'eventKey': eventKey,
      'messageCount': messageCount,
    };
  }

  NotificationModel copyWith({
    String? id,
    String? title,
    String? body,
    DateTime? createdAt,
    bool? isRead,
    String? requestStatus,
    String? relatedChatRoomId,
    String? chatRoomTitle,
    bool? isActivityGroup,
    String? eventKey,
    int? messageCount,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      recipientId: recipientId,
      type: type,
      title: title ?? this.title,
      body: body ?? this.body,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
      relatedActivityId: relatedActivityId,
      relatedCommunityId: relatedCommunityId,
      relatedUserId: relatedUserId,
      relatedChatRoomId: relatedChatRoomId ?? this.relatedChatRoomId,
      chatRoomTitle: chatRoomTitle ?? this.chatRoomTitle,
      isActivityGroup: isActivityGroup ?? this.isActivityGroup,
      actionType: actionType,
      senderId: senderId,
      senderName: senderName,
      senderPhotoUrl: senderPhotoUrl,
      requestStatus: requestStatus ?? this.requestStatus,
      eventKey: eventKey ?? this.eventKey,
      messageCount: messageCount ?? this.messageCount,
    );
  }
}
