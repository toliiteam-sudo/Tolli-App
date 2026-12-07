import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/notification_model.dart';
import '../services/activity_backend_service.dart';
import '../services/firestore_service.dart';

class NotificationRepository {
  final FirestoreService _firestoreService = FirestoreService.instance;

  /// Real-time stream of notifications for a specific recipient UID sorted newest first.
  /// Stream errors are surfaced to listeners so UI can render an error + retry state.
  Stream<List<NotificationModel>> watchNotifications(String recipientUid) {
    if (recipientUid.isEmpty) return Stream.value([]);

    return _firestoreService.db
        .collection('notifications')
        .where('recipientId', isEqualTo: recipientUid)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => NotificationModel.fromFirestore(doc))
          .toList();
      // Sort client side (newest first) to avoid requiring composite indexes initially
      list.sort((a, b) {
        final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });
      return list;
    });
  }

  /// Real-time stream of unread notification count for a recipient UID
  Stream<int> watchUnreadCount(String recipientUid) {
    if (recipientUid.isEmpty) return Stream.value(0);

    return _firestoreService.db
        .collection('notifications')
        .where('recipientId', isEqualTo: recipientUid)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length)
        .handleError((error) {
      debugPrint('Error watching unread notification count: $error');
      return 0;
    });
  }

  /// Create a new notification in Firestore (with deterministic docId & self-exclusion guard)
  Future<bool> createNotification(
    NotificationModel notification, {
    String? docId,
  }) async {
    if (notification.recipientId.isEmpty) return false;
    if (notification.senderId != null &&
        notification.senderId == notification.recipientId) {
      return false;
    }

    try {
      final col = _firestoreService.db.collection('notifications');
      final effectiveDocId = (docId != null && docId.isNotEmpty)
          ? docId
          : (notification.eventKey != null && notification.eventKey!.isNotEmpty
              ? notification.eventKey!
              : null);
      final docRef = effectiveDocId != null ? col.doc(effectiveDocId) : col.doc();
      final payload = notification.toFirestore();
      if (effectiveDocId != null &&
          (payload['eventKey'] == null ||
              payload['eventKey'].toString().isEmpty)) {
        payload['eventKey'] = effectiveDocId;
      }
      try {
        await docRef.set(payload, SetOptions(merge: true));
      } catch (writeErr) {
        // Fallback if updating an existing deterministic doc is rejected by older live rules
        if (effectiveDocId != null) {
          await col.doc().set(payload);
        } else {
          rethrow;
        }
      }
      debugPrint('Successfully created notification for recipient ${notification.recipientId}');
      return true;
    } catch (e) {
      debugPrint('Error creating notification: $e');
      return false;
    }
  }

  /// Upsert a coalesced chat notification per (roomId, recipientId) so rapid messages
  /// update the unread room card instead of flooding the notification feed.
  Future<bool> upsertCoalescedChatNotification({
    required String recipientId,
    required String roomId,
    required bool isActivityGroup,
    required String roomTitle,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String messagePreview,
    String? messageId,
  }) async {
    if (recipientId.isEmpty || roomId.isEmpty || senderId == recipientId) {
      return false;
    }

    final prefix = isActivityGroup ? 'act' : 'comm';
    final notifType = isActivityGroup
        ? NotificationTypes.chatMessage
        : NotificationTypes.communityChat;
    final docId = 'chat_${prefix}_${roomId}_$recipientId';
    final eventKey = messageId != null && messageId.isNotEmpty
        ? 'chat_${prefix}_${roomId}_${messageId}_$recipientId'
        : 'chat_${prefix}_${roomId}_${DateTime.now().millisecondsSinceEpoch}_$recipientId';

    try {
      final docRef = _firestoreService.db.collection('notifications').doc(docId);
      await _firestoreService.db.runTransaction((tx) async {
        final snap = await tx.get(docRef);
        final existing = snap.exists ? (snap.data() ?? {}) : null;

        if (existing != null &&
            messageId != null &&
            messageId.isNotEmpty &&
            existing['eventKey'] == eventKey) {
          return;
        }

        int nextCount = 1;
        String title = roomTitle.isNotEmpty
            ? roomTitle
            : (isActivityGroup ? 'Activity Chat' : 'Community Chat');
        if (existing != null && existing['isRead'] == false) {
          nextCount = ((existing['messageCount'] as num?)?.toInt() ?? 1) + 1;
          if (nextCount > 1) {
            title = '$title ($nextCount new messages)';
          }
        }

        tx.set(
          docRef,
          {
            'recipientId': recipientId,
            'type': notifType,
            'title': title,
            'body': '$senderName: $messagePreview',
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
            'relatedActivityId': isActivityGroup ? roomId : null,
            'relatedCommunityId': !isActivityGroup ? roomId : null,
            'relatedChatRoomId': roomId,
            'chatRoomTitle': roomTitle,
            'isActivityGroup': isActivityGroup,
            'actionType': notifType,
            'senderId': senderId,
            'senderName': senderName,
            'senderPhotoUrl': senderPhotoUrl,
            'eventKey': eventKey,
            'messageCount': nextCount,
          },
          SetOptions(merge: true),
        );
      });
      return true;
    } catch (e) {
      debugPrint('Coalesced chat notification transaction fallback ($e); creating fresh doc');
      try {
        final title = roomTitle.isNotEmpty
            ? roomTitle
            : (isActivityGroup ? 'Activity Chat' : 'Community Chat');
        await _firestoreService.db.collection('notifications').doc().set({
          'recipientId': recipientId,
          'type': notifType,
          'title': title,
          'body': '$senderName: $messagePreview',
          'createdAt': FieldValue.serverTimestamp(),
          'isRead': false,
          'relatedActivityId': isActivityGroup ? roomId : null,
          'relatedCommunityId': !isActivityGroup ? roomId : null,
          'relatedChatRoomId': roomId,
          'chatRoomTitle': roomTitle,
          'isActivityGroup': isActivityGroup,
          'actionType': notifType,
          'senderId': senderId,
          'senderName': senderName,
          'senderPhotoUrl': senderPhotoUrl,
          'eventKey': eventKey,
          'messageCount': 1,
        });
        return true;
      } catch (fallbackErr) {
        debugPrint('Error upserting coalesced chat notification: $fallbackErr');
        return false;
      }
    }
  }

  /// Mark all unread chat notifications for a specific room as read for [recipientUid]
  Future<bool> markRoomNotificationsAsRead({
    required String recipientUid,
    required String roomId,
    bool? isActivityGroup,
  }) async {
    if (recipientUid.isEmpty || roomId.isEmpty) return false;
    try {
      final snap = await _firestoreService.db
          .collection('notifications')
          .where('recipientId', isEqualTo: recipientUid)
          .where('isRead', isEqualTo: false)
          .get();

      final batch = _firestoreService.db.batch();
      int count = 0;
      for (final doc in snap.docs) {
        final model = NotificationModel.fromFirestore(doc);
        if (!model.isChatNotification) continue;
        if (model.effectiveChatRoomId != roomId) continue;
        if (isActivityGroup != null && model.isActivityGroup != isActivityGroup) {
          continue;
        }
        batch.update(doc.reference, {'isRead': true});
        count++;
      }
      if (count > 0) {
        await batch.commit();
      }
      return true;
    } catch (e) {
      debugPrint('Error marking room notifications as read: $e');
      return false;
    }
  }

  /// Delete a single notification from Firestore
  Future<bool> deleteNotification(String notificationId) async {
    if (notificationId.isEmpty) return false;

    try {
      await _firestoreService.db
          .collection('notifications')
          .doc(notificationId)
          .delete();
      return true;
    } catch (e) {
      debugPrint('Error deleting notification: $e');
      return false;
    }
  }

  /// Delete a join_request notification and any duplicates for the same activity + sender
  Future<bool> deleteJoinRequestNotifications({
    required String recipientUid,
    String? notificationId,
    String? activityId,
    String? senderUid,
  }) async {
    try {
      final batch = _firestoreService.db.batch();
      final Set<String> deletedIds = {};

      if (notificationId != null && notificationId.isNotEmpty) {
        batch.delete(_firestoreService.db.collection('notifications').doc(notificationId));
        deletedIds.add(notificationId);
      }

      if (recipientUid.isNotEmpty &&
          activityId != null &&
          activityId.isNotEmpty &&
          senderUid != null &&
          senderUid.isNotEmpty) {
        final deterministicId = 'join_${activityId}_$senderUid';
        if (!deletedIds.contains(deterministicId)) {
          batch.delete(_firestoreService.db.collection('notifications').doc(deterministicId));
          deletedIds.add(deterministicId);
        }

        final snap = await _firestoreService.db
            .collection('notifications')
            .where('recipientId', isEqualTo: recipientUid)
            .where('type', isEqualTo: NotificationTypes.joinRequest)
            .get();

        for (final doc in snap.docs) {
          final data = doc.data();
          if (data['relatedActivityId'] == activityId &&
              data['senderId'] == senderUid &&
              !deletedIds.contains(doc.id)) {
            batch.delete(doc.reference);
            deletedIds.add(doc.id);
          }
        }
      }

      if (deletedIds.isNotEmpty) {
        await batch.commit();
      }
      return true;
    } catch (e) {
      debugPrint('Error deleting join request notifications: $e');
      return false;
    }
  }

  /// Mark a single notification as read in Firestore (with non-fatal backend sync)
  Future<bool> markAsRead(String notificationId) async {
    if (notificationId.isEmpty) return false;

    try {
      await _firestoreService.db
          .collection('notifications')
          .doc(notificationId)
          .update({'isRead': true});
      unawaited(ActivityBackendService().markNotificationReadRemote(notificationId));
      return true;
    } catch (e) {
      debugPrint('Error marking notification as read: $e');
      return await ActivityBackendService().markNotificationReadRemote(notificationId);
    }
  }

  /// Delete all notifications for [recipientUid]
  Future<bool> clearAllNotifications(String recipientUid) async {
    if (recipientUid.isEmpty) return false;

    try {
      final query = await _firestoreService.db
          .collection('notifications')
          .where('recipientId', isEqualTo: recipientUid)
          .get();

      if (query.docs.isNotEmpty) {
        final batch = _firestoreService.db.batch();
        for (final doc in query.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
      unawaited(ActivityBackendService().clearAllNotificationsRemote());
      return true;
    } catch (e) {
      debugPrint('Error clearing all notifications: $e');
      return await ActivityBackendService().clearAllNotificationsRemote();
    }
  }

  /// Mark all unread notifications for a recipient UID as read in Firestore
  Future<bool> markAllAsRead(String recipientUid) async {
    if (recipientUid.isEmpty) return false;

    try {
      final query = await _firestoreService.db
          .collection('notifications')
          .where('recipientId', isEqualTo: recipientUid)
          .where('isRead', isEqualTo: false)
          .get();

      if (query.docs.isEmpty) return true;

      final batch = _firestoreService.db.batch();
      for (final doc in query.docs) {
        batch.update(doc.reference, {'isRead': true});
      }
      await batch.commit();
      unawaited(ActivityBackendService().markAllNotificationsReadRemote());
      return true;
    } catch (e) {
      debugPrint('Error marking all notifications as read: $e');
      return await ActivityBackendService().markAllNotificationsReadRemote();
    }
  }
}
