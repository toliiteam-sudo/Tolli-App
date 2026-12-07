import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/chat_message_model.dart';
import '../modules/chat/presenters/chat_hub_presenter.dart';
import '../repositories/notification_repository.dart';
import '../services/activity_backend_service.dart';
import '../services/firestore_service.dart';

class ActivityConversationSummary {
  final String id;
  final String activityId;
  final String title;
  final String lastMessage;
  final DateTime? lastMessageTime;
  final int participantCount;
  final bool isActive;

  const ActivityConversationSummary({
    required this.id,
    required this.activityId,
    required this.title,
    required this.lastMessage,
    this.lastMessageTime,
    required this.participantCount,
    this.isActive = true,
  });

  factory ActivityConversationSummary.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    final ts = data['lastMessageTime'] ?? data['createdAt'];
    DateTime? parsedTime;
    if (ts is Timestamp) {
      parsedTime = ts.toDate();
    } else if (ts is String) {
      parsedTime = DateTime.tryParse(ts);
    }

    final participantIds = data['participantIds'];
    final int count = participantIds is List ? participantIds.length : 1;

    return ActivityConversationSummary(
      id: doc.id,
      activityId: data['activityId'] as String? ?? doc.id,
      title: data['title'] as String? ?? 'Activity Chat',
      lastMessage: data['lastMessage'] as String? ?? 'Tap to open activity group chat',
      lastMessageTime: parsedTime,
      participantCount: count,
      isActive: data['isActive'] as bool? ?? true,
    );
  }
}

class CommunityRepository {
  final FirestoreService _firestoreService = FirestoreService.instance;

  DocumentReference<Map<String, dynamic>> _chatRoomRef(
    String roomId,
    bool isActivityGroup,
  ) {
    return (isActivityGroup
            ? _firestoreService.conversationsCollection
            : _firestoreService.communityCollection)
        .doc(roomId);
  }

  /// Real-time stream of activity group conversations a user participates in
  Stream<List<ActivityConversationSummary>> watchUserActivityConversations(String uid) {
    if (uid.isEmpty) return Stream.value([]);
    try {
      return _firestoreService.conversationsCollection
          .where('participantIds', arrayContains: uid)
          .snapshots()
          .map((snapshot) {
        final list = snapshot.docs
            .map(ActivityConversationSummary.fromFirestore)
            .where((c) => c.isActive)
            .toList();
        list.sort((a, b) {
          final aMs = a.lastMessageTime?.millisecondsSinceEpoch ?? 0;
          final bMs = b.lastMessageTime?.millisecondsSinceEpoch ?? 0;
          return bMs.compareTo(aMs);
        });
        return list;
      }).handleError((error) {
        debugPrint('Error in watchUserActivityConversations stream: $error');
        return <ActivityConversationSummary>[];
      });
    } catch (e) {
      debugPrint('[CommunityRepository] watchUserActivityConversations uninitialized: $e');
      return Stream.value(<ActivityConversationSummary>[]);
    }
  }

  /// Real-time stream of community or activity-group messages ordered by creation time
  Stream<List<ChatMessageModel>> watchCommunityMessages({
    String communityId = 'global',
    required String currentUid,
    int limit = 50,
    bool isActivityGroup = false,
  }) {
    try {
      return _chatRoomRef(communityId, isActivityGroup)
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((snapshot) {
        return snapshot.docs.reversed.map((doc) {
          return ChatMessageModel.fromFirestore(doc, currentUid);
        }).toList();
      }).handleError((error) {
        debugPrint('Error in watchCommunityMessages stream: $error');
        return <ChatMessageModel>[];
      });
    } catch (e) {
      debugPrint('[CommunityRepository] Firebase uninitialized: $e');
      return Stream.value(<ChatMessageModel>[]);
    }
  }

  /// Send a community or activity-group text message
  Future<bool> sendCommunityMessage({
    String communityId = 'global',
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String text,
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    try {
      final roomRef = _chatRoomRef(communityId, isActivityGroup);
      final msgDocRef = roomRef.collection('messages').doc();

      await msgDocRef.set({
        'senderId': senderId,
        'senderName': senderName,
        'senderPhotoUrl': senderPhotoUrl,
        'text': trimmed,
        'type': 'text',
        'deliveredTo': [senderId],
        'readBy': [senderId],
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (isActivityGroup) {
        await roomRef.update({
          'lastMessage': '$senderName: $trimmed',
          'lastMessageTime': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      }

      unawaited(_dispatchChatMessageNotification(
        roomId: communityId,
        isActivityGroup: isActivityGroup,
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        messagePreview: trimmed,
        messageType: 'text',
        messageId: msgDocRef.id,
        roomTitle: roomTitle,
      ));

      debugPrint('Successfully sent message in "$communityId" (activityGroup=$isActivityGroup)');
      return true;
    } catch (e) {
      debugPrint('Error sending message: $e');
      return false;
    }
  }

  /// Send a centered WhatsApp-style system event pill inside a group chat
  Future<bool> sendSystemMessage({
    required String communityId,
    required String actorId,
    required String text,
    String eventType = 'system_event',
    bool isActivityGroup = true,
  }) async {
    if (communityId.isEmpty || actorId.isEmpty || text.trim().isEmpty) return false;
    try {
      final roomRef = _chatRoomRef(communityId, isActivityGroup);
      final msgDocRef = roomRef.collection('messages').doc();
      await msgDocRef.set({
        'senderId': actorId,
        'senderName': 'System',
        'text': text.trim(),
        'type': 'system',
        'eventType': eventType,
        'deliveredTo': [actorId],
        'readBy': [actorId],
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (isActivityGroup) {
        await roomRef.update({
          'lastMessage': text.trim(),
          'lastMessageTime': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      }
      return true;
    } catch (e) {
      debugPrint('Error sending system message: $e');
      return false;
    }
  }

  /// Upload image or video media to Firebase Storage, falling back cleanly when Storage is unavailable.
  Future<String?> uploadChatMedia({
    required String communityId,
    required dynamic mediaFile, // XFile
    bool isVideo = false,
  }) async {
    final Uint8List bytes;
    try {
      bytes = await mediaFile.readAsBytes();
    } catch (e) {
      debugPrint('Error reading chat media bytes: $e');
      return null;
    }

    final fileName = '${DateTime.now().millisecondsSinceEpoch}_${mediaFile.name}';
    final folder = isVideo ? 'chat_videos' : 'chat_images';
    final contentType = isVideo ? 'video/mp4' : 'image/jpeg';

    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child(folder)
          .child(communityId)
          .child(fileName);
      final uploadTask = await ref.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      debugPrint('Firebase Storage unavailable ($e); attempting Render media fallback...');
    }

    if (isVideo || bytes.length > 680 * 1024) {
      debugPrint('Media fallback skipped (video=$isVideo, size=${bytes.length} bytes).');
      return null;
    }

    final b64 = base64Encode(bytes);
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token != null && token.isNotEmpty) {
        final resp = await http
            .post(
              Uri.parse('${ActivityBackendService.baseUrl}/api/chat-media/upload'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode({
                'communityId': communityId,
                'contentType': contentType,
                'dataBase64': b64,
              }),
            )
            .timeout(const Duration(seconds: 12));
        if (resp.statusCode == 200) {
          final parsed = jsonDecode(resp.body) as Map<String, dynamic>;
          final url = parsed['url'] as String?;
          if (url != null && url.isNotEmpty) return url;
        }
      }
    } catch (e) {
      debugPrint('Render media upload fallback skipped: $e');
    }

    // Immediate offline/pre-deploy fallback for compact JPEG photos (<650 KB)
    return 'data:$contentType;base64,$b64';
  }

  /// Upload image to Firebase Storage and return download URL
  Future<String?> uploadChatImage({
    required String communityId,
    required dynamic imageFile, // XFile
  }) async {
    return uploadChatMedia(communityId: communityId, mediaFile: imageFile, isVideo: false);
  }

  /// Send an image message
  Future<bool> sendImageMessage({
    String communityId = 'global',
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String imageUrl,
    String text = '📷 Photo',
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    try {
      final roomRef = _chatRoomRef(communityId, isActivityGroup);
      final msgDocRef = roomRef.collection('messages').doc();

      await msgDocRef.set({
        'senderId': senderId,
        'senderName': senderName,
        'senderPhotoUrl': senderPhotoUrl,
        'text': text,
        'type': 'image',
        'imageUrl': imageUrl,
        'mediaUrl': imageUrl,
        'deliveredTo': [senderId],
        'readBy': [senderId],
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (isActivityGroup) {
        await roomRef.update({
          'lastMessage': '$senderName: $text',
          'lastMessageTime': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      }

      unawaited(_dispatchChatMessageNotification(
        roomId: communityId,
        isActivityGroup: isActivityGroup,
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        messagePreview: text,
        messageType: 'image',
        messageId: msgDocRef.id,
        roomTitle: roomTitle,
      ));

      debugPrint('Successfully sent image message in "$communityId" (activityGroup=$isActivityGroup)');
      return true;
    } catch (e) {
      debugPrint('Error sending image message: $e');
      return false;
    }
  }

  /// Send a video message
  Future<bool> sendVideoMessage({
    required String communityId,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String mediaUrl,
    String? mediaName,
    bool isActivityGroup = false,
    String? roomTitle,
  }) async {
    try {
      final roomRef = _chatRoomRef(communityId, isActivityGroup);
      final msgDocRef = roomRef.collection('messages').doc();
      const summaryText = '🎥 Video';

      await msgDocRef.set({
        'senderId': senderId,
        'senderName': senderName,
        'senderPhotoUrl': senderPhotoUrl,
        'text': summaryText,
        'type': 'video',
        'mediaUrl': mediaUrl,
        'mediaMimeType': 'video/mp4',
        'mediaName': ?mediaName,
        'deliveredTo': [senderId],
        'readBy': [senderId],
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (isActivityGroup) {
        await roomRef.update({
          'lastMessage': '$senderName: $summaryText',
          'lastMessageTime': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      }

      unawaited(_dispatchChatMessageNotification(
        roomId: communityId,
        isActivityGroup: isActivityGroup,
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        messagePreview: summaryText,
        messageType: 'video',
        messageId: msgDocRef.id,
        roomTitle: roomTitle,
      ));
      return true;
    } catch (e) {
      debugPrint('Error sending video message: $e');
      return false;
    }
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
    try {
      final roomRef = _chatRoomRef(communityId, isActivityGroup);
      final msgDocRef = roomRef.collection('messages').doc();
      final summaryText = '📍 ${location.name}';

      await msgDocRef.set({
        'senderId': senderId,
        'senderName': senderName,
        'senderPhotoUrl': senderPhotoUrl,
        'text': summaryText,
        'type': 'location',
        'location': location.toMap(),
        'deliveredTo': [senderId],
        'readBy': [senderId],
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (isActivityGroup) {
        await roomRef.update({
          'lastMessage': '$senderName: $summaryText',
          'lastMessageTime': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      }

      unawaited(_dispatchChatMessageNotification(
        roomId: communityId,
        isActivityGroup: isActivityGroup,
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        messagePreview: summaryText,
        messageType: 'location',
        messageId: msgDocRef.id,
        roomTitle: roomTitle,
      ));
      return true;
    } catch (e) {
      debugPrint('Error sending location message: $e');
      return false;
    }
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
    final cleanOpts = options.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (cleanQ.isEmpty || cleanOpts.length < 2) return false;

    try {
      final roomRef = _chatRoomRef(communityId, isActivityGroup);
      final msgDocRef = roomRef.collection('messages').doc();
      final pollOpts = <Map<String, dynamic>>[];
      for (int i = 0; i < cleanOpts.length; i++) {
        pollOpts.add({'id': 'opt_$i', 'text': cleanOpts[i]});
      }

      await msgDocRef.set({
        'senderId': senderId,
        'senderName': senderName,
        'senderPhotoUrl': senderPhotoUrl,
        'text': '📊 $cleanQ',
        'type': 'poll',
        'pollQuestion': cleanQ,
        'pollOptions': pollOpts,
        'pollVotes': <String, List<String>>{},
        'allowMultiple': allowMultiple,
        'deliveredTo': [senderId],
        'readBy': [senderId],
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (isActivityGroup) {
        await roomRef.update({
          'lastMessage': '$senderName created a poll: $cleanQ',
          'lastMessageTime': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      }

      unawaited(_dispatchChatMessageNotification(
        roomId: communityId,
        isActivityGroup: isActivityGroup,
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        messagePreview: '📊 $cleanQ',
        messageType: 'poll',
        messageId: msgDocRef.id,
        roomTitle: roomTitle,
      ));
      return true;
    } catch (e) {
      debugPrint('Error sending poll message: $e');
      return false;
    }
  }

  Future<void> _dispatchChatMessageNotification({
    required String roomId,
    required bool isActivityGroup,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String messagePreview,
    required String messageType,
    required String messageId,
    String? roomTitle,
  }) async {
    try {
      String resolvedTitle = (roomTitle ?? '').trim();
      final recipients = <String>{};

      if (isActivityGroup) {
        final convSnap = await _firestoreService.conversationsCollection.doc(roomId).get();
        if (convSnap.exists) {
          final cData = convSnap.data() ?? {};
          if (resolvedTitle.isEmpty && cData['title'] is String) {
            resolvedTitle = (cData['title'] as String).trim();
          }
          final pIds = cData['participantIds'];
          if (pIds is List) {
            for (final id in pIds) {
              if (id is String && id.isNotEmpty) recipients.add(id);
            }
          }
        }
        if (recipients.isEmpty || resolvedTitle.isEmpty) {
          final actSnap = await _firestoreService.activitiesCollection.doc(roomId).get();
          if (actSnap.exists) {
            final aData = actSnap.data() ?? {};
            if (resolvedTitle.isEmpty && aData['title'] is String) {
              resolvedTitle = '${(aData['title'] as String).trim()} Chat';
            }
            if (aData['hostId'] is String && (aData['hostId'] as String).isNotEmpty) {
              recipients.add(aData['hostId'] as String);
            }
            final pIds = aData['participantIds'];
            if (pIds is List) {
              for (final id in pIds) {
                if (id is String && id.isNotEmpty) recipients.add(id);
              }
            }
          }
        }
      } else {
        if (resolvedTitle.isEmpty) {
          resolvedTitle = ChatHubPresenter.discoverAndLocalCatalog[roomId]?.title ?? '';
        }
        if (resolvedTitle.isEmpty) {
          final commSnap = await _firestoreService.communityCollection.doc(roomId).get();
          if (commSnap.exists && commSnap.data()?['title'] is String) {
            resolvedTitle = (commSnap.data()!['title'] as String).trim();
          }
        }
        final membersSnap = await _firestoreService.communityCollection
            .doc(roomId)
            .collection('members')
            .get();
        for (final m in membersSnap.docs) {
          if (m.id.isNotEmpty) recipients.add(m.id);
        }
      }

      if (resolvedTitle.isEmpty) {
        resolvedTitle = isActivityGroup ? 'Activity Chat' : 'Community Chat';
      }

      recipients.remove(senderId);
      if (recipients.isEmpty) return;

      final backendSent = await ActivityBackendService().notifyChatMessage(
        roomId: roomId,
        isActivityGroup: isActivityGroup,
        roomTitle: resolvedTitle,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        messagePreview: messagePreview,
        messageType: messageType,
        messageId: messageId,
        recipientIds: recipients.toList(),
      );
      if (backendSent) return;

      final notifRepo = NotificationRepository();
      for (final recipientId in recipients) {
        await notifRepo.upsertCoalescedChatNotification(
          recipientId: recipientId,
          roomId: roomId,
          isActivityGroup: isActivityGroup,
          roomTitle: resolvedTitle,
          senderId: senderId,
          senderName: senderName,
          senderPhotoUrl: senderPhotoUrl,
          messagePreview: messagePreview,
          messageId: messageId,
        );
      }
    } catch (e) {
      debugPrint('Chat notification dispatch skipped: $e');
    }
  }

  /// Atomically toggle or cast a user's vote on a poll message
  Future<bool> voteOnPoll({
    required String communityId,
    required String messageId,
    required String uid,
    required String optionId,
    bool isActivityGroup = false,
  }) async {
    if (communityId.isEmpty || messageId.isEmpty || uid.isEmpty) return false;
    try {
      final msgRef = _chatRoomRef(communityId, isActivityGroup)
          .collection('messages')
          .doc(messageId);

      await _firestoreService.db.runTransaction((tx) async {
        final snap = await tx.get(msgRef);
        if (!snap.exists) return;
        final data = snap.data() ?? {};
        final allowMultiple = data['allowMultiple'] as bool? ?? false;
        final rawVotes = data['pollVotes'];
        final Map<String, List<String>> nextVotes = {};
        if (rawVotes is Map) {
          rawVotes.forEach((k, v) {
            if (v is List) {
              nextVotes[k.toString()] = v.map((e) => e.toString()).toList();
            } else if (v is String && v.isNotEmpty) {
              nextVotes[k.toString()] = [v];
            }
          });
        }

        final existing = List<String>.from(nextVotes[uid] ?? const []);
        if (allowMultiple) {
          if (existing.contains(optionId)) {
            existing.remove(optionId);
          } else {
            existing.add(optionId);
          }
          nextVotes[uid] = existing;
        } else {
          if (existing.contains(optionId)) {
            nextVotes[uid] = [];
          } else {
            nextVotes[uid] = [optionId];
          }
        }

        tx.update(msgRef, {'pollVotes': nextVotes});
      });
      return true;
    } catch (e) {
      debugPrint('Error voting on poll: $e');
      return false;
    }
  }

  /// Marks visible messages from other users as delivered and read by [uid] for grey/blue ticks
  Future<void> markMessagesDeliveredAndRead({
    required String communityId,
    required String uid,
    required List<ChatMessageModel> messages,
    bool isActivityGroup = false,
  }) async {
    if (communityId.isEmpty || uid.isEmpty || messages.isEmpty) return;
    try {
      final roomRef = _chatRoomRef(communityId, isActivityGroup);
      final batch = _firestoreService.db.batch();
      int pendingWrites = 0;

      for (final msg in messages) {
        if (msg.id.isEmpty || msg.isSystem) continue;
        if (msg.senderId == uid) continue;
        final needsDelivered = !msg.deliveredTo.contains(uid);
        final needsRead = !msg.readBy.contains(uid);
        if (!needsDelivered && !needsRead) continue;

        final msgRef = roomRef.collection('messages').doc(msg.id);
        batch.update(msgRef, {
          if (needsDelivered) 'deliveredTo': FieldValue.arrayUnion([uid]),
          if (needsRead) 'readBy': FieldValue.arrayUnion([uid]),
        });
        pendingWrites++;
        if (pendingWrites >= 25) break;
      }

      if (pendingWrites > 0) {
        await batch.commit();
      }
    } catch (e) {
      debugPrint('Error marking messages read/delivered: $e');
    }
  }

  /// Stream of user's real joined communities from Firestore
  Stream<List<String>> watchJoinedCommunityIds(String uid) {
    if (uid.isEmpty) return Stream.value([]);
    return _firestoreService.usersCollection
        .doc(uid)
        .collection('joined_communities')
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => doc.id).toList())
        .handleError((error) {
      debugPrint('Error in watchJoinedCommunityIds stream: $error');
      return <String>[];
    });
  }

  /// Join a community genuinely: creates membership and dispatches system event message ONCE
  Future<bool> joinCommunity({
    required String communityId,
    required String uid,
    required String userName,
    String? userPhotoUrl,
    required String communityTitle,
  }) async {
    if (uid.isEmpty || communityId.isEmpty) return false;

    try {
      final memberRef = _firestoreService.communityCollection
          .doc(communityId)
          .collection('members')
          .doc(uid);

      final userJoinedRef = _firestoreService.usersCollection
          .doc(uid)
          .collection('joined_communities')
          .doc(communityId);

      final memberDoc = await memberRef.get();
      if (!memberDoc.exists) {
        final batch = _firestoreService.db.batch();

        batch.set(memberRef, {
          'uid': uid,
          'name': userName,
          'photoUrl': userPhotoUrl,
          'joinedAt': FieldValue.serverTimestamp(),
        });

        batch.set(userJoinedRef, {
          'communityId': communityId,
          'title': communityTitle,
          'joinedAt': FieldValue.serverTimestamp(),
        });

        final msgDocRef = _firestoreService.communityCollection
            .doc(communityId)
            .collection('messages')
            .doc();

        batch.set(msgDocRef, {
          'senderId': uid,
          'senderName': userName,
          'senderPhotoUrl': userPhotoUrl,
          'text': '$userName joined the community',
          'type': 'system',
          'eventType': 'user_joined',
          'createdAt': FieldValue.serverTimestamp(),
        });

        await batch.commit();
        debugPrint('Successfully joined community $communityId for $uid');
      }
      return true;
    } catch (e) {
      debugPrint('Error joining community: $e');
      return false;
    }
  }

  /// Leave a community
  Future<bool> leaveCommunity({
    required String communityId,
    required String uid,
  }) async {
    if (uid.isEmpty || communityId.isEmpty) return false;

    try {
      final batch = _firestoreService.db.batch();

      final memberRef = _firestoreService.communityCollection
          .doc(communityId)
          .collection('members')
          .doc(uid);
      batch.delete(memberRef);

      final userJoinedRef = _firestoreService.usersCollection
          .doc(uid)
          .collection('joined_communities')
          .doc(communityId);
      batch.delete(userJoinedRef);

      await batch.commit();
      debugPrint('Successfully left community $communityId for $uid');
      return true;
    } catch (e) {
      debugPrint('Error leaving community: $e');
      return false;
    }
  }
}
