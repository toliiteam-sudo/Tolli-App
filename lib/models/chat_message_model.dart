import 'package:cloud_firestore/cloud_firestore.dart';

enum ChatMessageDeliveryStatus {
  sent, // single grey tick
  delivered, // double grey tick
  read, // double blue tick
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

  factory ChatPollData.fromFirestoreData(Map<String, dynamic> data) {
    final rawOptions = data['pollOptions'];
    final List<ChatPollOption> parsedOptions = [];
    if (rawOptions is List) {
      for (int i = 0; i < rawOptions.length; i++) {
        final item = rawOptions[i];
        if (item is Map<String, dynamic>) {
          parsedOptions.add(ChatPollOption.fromMap(item, index: i));
        } else if (item is Map) {
          parsedOptions.add(ChatPollOption.fromMap(Map<String, dynamic>.from(item), index: i));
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
          parsedVotes[uid] = value.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
        } else if (value is String && value.isNotEmpty) {
          parsedVotes[uid] = [value];
        }
      });
    }

    return ChatPollData(
      question: (data['pollQuestion'] as String?)?.trim() ?? (data['text'] as String?) ?? 'Poll',
      options: parsedOptions,
      votes: parsedVotes,
      allowMultiple: data['allowMultiple'] as bool? ?? false,
    );
  }
}

class ChatMessageModel {
  final String id;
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
  final String? mediaUrl;
  final String? mediaMimeType;
  final String? mediaName;
  final ChatLocationData? locationData;
  final ChatPollData? pollData;
  final List<String> deliveredTo;
  final List<String> readBy;

  const ChatMessageModel({
    required this.id,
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
    this.mediaUrl,
    this.mediaMimeType,
    this.mediaName,
    this.locationData,
    this.pollData,
    this.deliveredTo = const [],
    this.readBy = const [],
  });

  bool get isSystem => type == 'system';
  bool get isImage => type == 'image' || (imageUrl != null && imageUrl!.isNotEmpty && type != 'video');
  bool get isVideo => type == 'video';
  bool get isLocation => type == 'location' && locationData != null;
  bool get isPoll => type == 'poll' && pollData != null;

  /// Resolves WhatsApp-style tick status for the sender's messages
  ChatMessageDeliveryStatus get deliveryStatus {
    final othersRead = readBy.any((uid) => uid.isNotEmpty && uid != senderId);
    if (othersRead) return ChatMessageDeliveryStatus.read;
    final othersDelivered = deliveredTo.any((uid) => uid.isNotEmpty && uid != senderId);
    if (othersDelivered) return ChatMessageDeliveryStatus.delivered;
    return ChatMessageDeliveryStatus.sent;
  }

  factory ChatMessageModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
    String currentUid,
  ) {
    final data = doc.data() ?? {};
    final String senderId = data['senderId'] as String? ?? '';
    final String senderName = data['senderName'] as String? ?? (data['sender'] as String? ?? 'User');
    final String text = data['text'] as String? ?? '';
    final String? photoUrl = data['senderPhotoUrl'] as String?;
    final String? imageUrl = data['imageUrl'] as String?;
    final String? mediaUrl = data['mediaUrl'] as String? ?? imageUrl;
    final String msgType = (data['type'] as String?) ??
        (imageUrl != null && imageUrl.isNotEmpty ? 'image' : 'text');

    DateTime? createdDateTime;
    final ts = data['createdAt'];
    if (ts is Timestamp) {
      createdDateTime = ts.toDate();
    } else if (ts is String) {
      createdDateTime = DateTime.tryParse(ts);
    }
    createdDateTime ??= DateTime.now();

    final hour = createdDateTime.hour % 12 == 0 ? 12 : createdDateTime.hour % 12;
    final minute = createdDateTime.minute.toString().padLeft(2, '0');
    final period = createdDateTime.hour >= 12 ? 'PM' : 'AM';
    final timeStr = '$hour:$minute $period';

    ChatLocationData? locationData;
    if (msgType == 'location' && data['location'] is Map) {
      locationData = ChatLocationData.fromMap(Map<String, dynamic>.from(data['location'] as Map));
    }

    ChatPollData? pollData;
    if (msgType == 'poll' || data['pollOptions'] is List) {
      pollData = ChatPollData.fromFirestoreData(data);
    }

    final deliveredList = data['deliveredTo'] is List
        ? (data['deliveredTo'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final readList = data['readBy'] is List
        ? (data['readBy'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    return ChatMessageModel(
      id: doc.id,
      senderId: senderId,
      sender: senderId == currentUid ? 'You' : senderName,
      senderPhotoUrl: photoUrl,
      text: text,
      time: timeStr,
      isMe: senderId.isNotEmpty && senderId == currentUid,
      createdAt: createdDateTime,
      type: msgType,
      eventType: data['eventType'] as String?,
      imageUrl: imageUrl,
      mediaUrl: mediaUrl,
      mediaMimeType: data['mediaMimeType'] as String?,
      mediaName: data['mediaName'] as String?,
      locationData: locationData,
      pollData: pollData,
      deliveredTo: deliveredList,
      readBy: readList,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'senderId': senderId,
      'senderName': sender,
      'senderPhotoUrl': senderPhotoUrl,
      'text': text,
      'type': type,
      if (eventType != null) 'eventType': eventType,
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (mediaUrl != null) 'mediaUrl': mediaUrl,
      if (mediaMimeType != null) 'mediaMimeType': mediaMimeType,
      if (mediaName != null) 'mediaName': mediaName,
      if (locationData != null) 'location': locationData!.toMap(),
      if (pollData != null) ...{
        'pollQuestion': pollData!.question,
        'pollOptions': pollData!.options.map((o) => o.toMap()).toList(),
        'pollVotes': pollData!.votes,
        'allowMultiple': pollData!.allowMultiple,
      },
      'deliveredTo': deliveredTo,
      'readBy': readBy,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
