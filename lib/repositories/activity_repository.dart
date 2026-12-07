import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/activity_model.dart';
import '../models/activity_request_model.dart';
import '../models/notification_model.dart';
import '../repositories/notification_repository.dart';
import '../services/activity_backend_service.dart';
import '../services/firestore_service.dart';
import '../utils/activity_schedule_validator.dart';

class RxStreamCombine {
  static Stream<R> combineTwo<A, B, R>(
    Stream<A> streamA,
    Stream<B> streamB,
    R Function(A a, B b) combiner,
  ) {
    late StreamController<R> controller;
    StreamSubscription<A>? subA;
    StreamSubscription<B>? subB;
    A? lastA;
    B? lastB;
    bool hasA = false;
    bool hasB = false;

    void update() {
      if (hasA || hasB) {
        final valA = hasA ? lastA! : (<ActivityModel>[] is A ? <ActivityModel>[] as A : (lastA ?? <dynamic>[] as dynamic));
        final valB = hasB ? lastB! : (<ActivityModel>[] is B ? <ActivityModel>[] as B : (lastB ?? <dynamic>[] as dynamic));
        controller.add(combiner(valA, valB));
      }
    }

    controller = StreamController<R>(
      onListen: () {
        subA = streamA.listen((a) {
          lastA = a;
          hasA = true;
          update();
        }, onError: controller.addError);
        subB = streamB.listen((b) {
          lastB = b;
          hasB = true;
          update();
        }, onError: controller.addError);
      },
      onCancel: () {
        subA?.cancel();
        subB?.cancel();
      },
    );

    return controller.stream;
  }

  static Stream<R> combineThree<A, B, C, R>(
    Stream<A> streamA,
    Stream<B> streamB,
    Stream<C> streamC,
    R Function(A? a, B? b, C? c) combiner,
  ) {
    late StreamController<R> controller;
    StreamSubscription<A>? subA;
    StreamSubscription<B>? subB;
    StreamSubscription<C>? subC;
    A? lastA;
    B? lastB;
    C? lastC;
    bool hasA = false;
    bool hasB = false;
    bool hasC = false;

    void update() {
      if (hasA || hasB || hasC) {
        controller.add(combiner(lastA, lastB, lastC));
      }
    }

    controller = StreamController<R>(
      onListen: () {
        subA = streamA.listen((a) {
          lastA = a;
          hasA = true;
          update();
        }, onError: controller.addError);
        subB = streamB.listen((b) {
          lastB = b;
          hasB = true;
          update();
        }, onError: controller.addError);
        subC = streamC.listen((c) {
          lastC = c;
          hasC = true;
          update();
        }, onError: controller.addError);
      },
      onCancel: () {
        subA?.cancel();
        subB?.cancel();
        subC?.cancel();
      },
    );

    return controller.stream;
  }
}

class ActivityRepository {
  final FirestoreService _firestoreService = FirestoreService.instance;

  /// Stream of all real-time activities from Firestore (filtered for Explore)
  Stream<List<ActivityModel>> watchActivities({String? currentUid}) {
    return _firestoreService.activitiesCollection
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        return ActivityModel.fromFirestore(doc, currentUid: currentUid);
      }).where((activity) {
        if (activity.status == 'cancelled' || activity.status == 'completed' || activity.status == 'expired') return false;
        if (activity.isExpired) return false;

        // Determine whether the current user is a host or participant.
        // Check the hostId field directly rather than the derived isHost flag
        // so this works correctly even during an auth-state race where
        // currentUid arrives after the first snapshot.
        final isParticipant = currentUid != null &&
            currentUid.isNotEmpty &&
            (activity.hostId == currentUid ||
                (activity.participantIds != null && activity.participantIds!.contains(currentUid)));

        // Only hide a full activity from non-participants (e.g. in Explore).
        // Hosts and joined participants must always see it.
        if (!isParticipant && activity.joinedPlayers >= activity.totalPlayers) {
          return false;
        }
        return true;
      }).toList();

      list.sort((a, b) {
        final dtA = a.date ?? DateTime.fromMillisecondsSinceEpoch(0);
        final dtB = b.date ?? DateTime.fromMillisecondsSinceEpoch(0);
        return dtA.compareTo(dtB);
      });

      return list;
    }).handleError((error) {
      debugPrint('Error in watchActivities stream: $error');
      return <ActivityModel>[];
    });
  }

  /// Stream of activities where [uid] is a host or approved participant (Upcoming Activities)
  Stream<List<ActivityModel>> watchUserUpcomingActivities(String uid) {
    if (uid.isEmpty) return Stream.value([]);
    
    return _firestoreService.activitiesCollection
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        return ActivityModel.fromFirestore(doc, currentUid: uid);
      }).where((activity) {
        if (activity.status == 'cancelled' || activity.status == 'completed' || activity.status == 'expired') {
          return false;
        }
        if (activity.isExpired) {
          return false;
        }
        final isParticipant = activity.hostId == uid ||
            activity.isHost ||
            (activity.participantIds != null && activity.participantIds!.contains(uid));
        return isParticipant;
      }).toList();

      list.sort((a, b) {
        final dateA = a.date ?? DateTime.fromMillisecondsSinceEpoch(0);
        final dateB = b.date ?? DateTime.fromMillisecondsSinceEpoch(0);
        return dateA.compareTo(dateB);
      });

      return list;
    }).handleError((error) {
      debugPrint('Error in watchUserUpcomingActivities stream: $error');
      return <ActivityModel>[];
    });
  }

  /// Stream of activities hosted by [uid]
  Stream<List<ActivityModel>> watchUserHostedActivities(String uid) {
    return _firestoreService.activitiesCollection
        .where('hostId', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return ActivityModel.fromFirestore(doc, currentUid: uid);
      }).toList();
    }).handleError((error) {
      debugPrint('Error in watchUserHostedActivities stream: $error');
      return <ActivityModel>[];
    });
  }

  /// Stream of a single activity details by ID
  Stream<ActivityModel?> watchActivityDetail(String activityId, {String? currentUid}) {
    return _firestoreService.activitiesCollection
        .doc(activityId)
        .snapshots()
        .map((doc) {
      if (!doc.exists) return null;
      return ActivityModel.fromFirestore(doc, currentUid: currentUid);
    }).handleError((error) {
      debugPrint('Error in watchActivityDetail stream: $error');
      return null;
    });
  }

  /// Stream to watch if a specific user is a participant of an activity
  Stream<bool> watchUserParticipantStatus(String activityId, String uid) {
    if (uid.isEmpty) return Stream.value(false);
    return _firestoreService.activitiesCollection
        .doc(activityId)
        .collection('participants')
        .doc(uid)
        .snapshots()
        .map((doc) => doc.exists)
        .handleError((error) => false);
  }

  /// Stream to watch if a specific user has a request status for an activity
  Stream<String?> watchUserRequestStatus(String activityId, String uid) {
    if (uid.isEmpty) return Stream.value(null);
    return _firestoreService.activitiesCollection
        .doc(activityId)
        .collection('requests')
        .doc(uid)
        .snapshots()
        .map((doc) => doc.exists ? (doc.data()?['status'] as String?) : null)
        .handleError((error) => null);
  }

  /// Single source of truth stream for an activity's membership status for a given user
  Stream<ActivityMembershipStatus> watchActivityMembershipStatus(String activityId, String uid) {
    if (activityId.isEmpty || uid.isEmpty) {
      return Stream.value(ActivityMembershipStatus.notJoined);
    }

    final activityStream = _firestoreService.activitiesCollection.doc(activityId).snapshots();
    final participantStream = _firestoreService.activitiesCollection
        .doc(activityId)
        .collection('participants')
        .doc(uid)
        .snapshots();
    final requestStream = _firestoreService.activitiesCollection
        .doc(activityId)
        .collection('requests')
        .doc(uid)
        .snapshots();

    return RxStreamCombine.combineThree<
        DocumentSnapshot<Map<String, dynamic>>,
        DocumentSnapshot<Map<String, dynamic>>,
        DocumentSnapshot<Map<String, dynamic>>,
        ActivityMembershipStatus>(
      activityStream,
      participantStream,
      requestStream,
      (actSnap, partSnap, reqSnap) {
        if (actSnap == null || !actSnap.exists) return ActivityMembershipStatus.notJoined;
        final actData = actSnap.data();
        final hostId = actData?['hostId'] as String? ?? '';
        final participantIds = List<String>.from(actData?['participantIds'] ?? []);

        if (hostId.isNotEmpty && hostId == uid) {
          return ActivityMembershipStatus.host;
        }

        if ((partSnap != null && partSnap.exists) || participantIds.contains(uid)) {
          return ActivityMembershipStatus.joined;
        }

        if (reqSnap != null && reqSnap.exists) {
          final status = reqSnap.data()?['status'] as String?;
          if (status == 'pending') {
            return ActivityMembershipStatus.pending;
          }
        }

        return ActivityMembershipStatus.notJoined;
      },
    );
  }

  /// Fetch a single activity by ID from Firestore
  Future<ActivityModel?> getActivityById(String activityId, {String? currentUid}) async {
    if (activityId.isEmpty) return null;
    try {
      final doc = await _firestoreService.activitiesCollection.doc(activityId).get();
      if (!doc.exists) return null;
      return ActivityModel.fromFirestore(doc, currentUid: currentUid);
    } catch (e) {
      debugPrint('Error fetching activity "$activityId": $e');
      return null;
    }
  }

  /// Retrieve active joined/hosted activities and active pending join requests for [uid]
  Future<({List<ActivityModel> joinedAndHosted, List<ActivityModel> pendingRequests})>
      getUserActiveScheduleActivities(String uid) async {
    if (uid.isEmpty) {
      return (joinedAndHosted: <ActivityModel>[], pendingRequests: <ActivityModel>[]);
    }

    try {
      final snapshot = await _firestoreService.activitiesCollection.get();
      final joinedAndHosted = <ActivityModel>[];
      final pendingCandidates = <ActivityModel>[];

      for (final doc in snapshot.docs) {
        final activity = ActivityModel.fromFirestore(doc, currentUid: uid);
        if (ActivityScheduleValidator.isTerminalStatus(activity.status) || activity.isExpired) {
          continue;
        }
        final isMember = activity.hostId == uid ||
            activity.coHostIds.contains(uid) ||
            (activity.participantIds?.contains(uid) ?? false);
        if (isMember) {
          joinedAndHosted.add(activity);
        } else {
          pendingCandidates.add(activity);
        }
      }

      final pendingRequests = <ActivityModel>[];
      if (pendingCandidates.isNotEmpty) {
        final checks = await Future.wait(
          pendingCandidates.map((act) async {
            try {
              final reqDoc = await _firestoreService.activitiesCollection
                  .doc(act.id)
                  .collection('requests')
                  .doc(uid)
                  .get();
              if (!reqDoc.exists) return null;
              final reqStatus = (reqDoc.data()?['status'] as String? ?? '').toLowerCase();
              if (reqStatus == 'pending') return act;
            } catch (_) {}
            return null;
          }),
        );
        pendingRequests.addAll(checks.whereType<ActivityModel>());
      }

      return (joinedAndHosted: joinedAndHosted, pendingRequests: pendingRequests);
    } catch (e) {
      debugPrint('Error querying user active schedule activities: $e');
      return (joinedAndHosted: <ActivityModel>[], pendingRequests: <ActivityModel>[]);
    }
  }

  /// Validated direct join or waitlist entry (client pre-check + atomic backend enforcement)
  Future<ActivityActionResult> joinActivityValidated({
    required ActivityModel activity,
    required String uid,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
    bool joinWaitlist = false,
    bool paymentVerified = false,
    bool viaShareLink = false,
    int travelBufferMinutes = ActivityScheduleValidator.defaultTravelBufferMinutes,
  }) async {
    if (activity.id.isEmpty || uid.isEmpty) {
      return const ActivityActionResult(
        success: false,
        code: 'INVALID_INPUT',
        message: 'Invalid activity or user session.',
      );
    }

    if (ActivityScheduleValidator.isTerminalStatus(activity.status) || activity.isExpired) {
      return const ActivityActionResult(
        success: false,
        code: 'ACTIVITY_UNAVAILABLE',
        message: 'This activity is no longer available to join.',
      );
    }

    if (activity.hostId == uid || activity.coHostIds.contains(uid)) {
      return const ActivityActionResult(
        success: false,
        code: 'ALREADY_HOST',
        message: 'Hosts and co-hosts are already part of this activity.',
      );
    }

    if (activity.participantIds?.contains(uid) ?? false) {
      return const ActivityActionResult(
        success: true,
        code: 'ALREADY_JOINED',
        status: 'joined',
        message: 'You have already joined this activity.',
      );
    }

    final schedule = await getUserActiveScheduleActivities(uid);
    final conflict = ActivityScheduleValidator.findConflictingActivity(
      targetActivity: activity,
      userActivities: schedule.joinedAndHosted,
      pendingRequestActivities: schedule.pendingRequests,
      countPendingRequests: true,
      travelBufferMinutes: travelBufferMinutes,
    );
    if (conflict != null) {
      return ActivityActionResult(
        success: false,
        code: 'TIME_CONFLICT',
        message: 'You already have another activity scheduled during this time. Please choose a different activity.',
        conflictingActivityId: conflict.activityId,
        conflictingActivityTitle: conflict.title,
      );
    }

    final backendResult = await ActivityBackendService().joinActivity(
      activityId: activity.id,
      userName: userName,
      userUsername: userUsername,
      userPhotoUrl: userPhotoUrl,
      joinWaitlist: joinWaitlist,
      paymentVerified: paymentVerified,
      viaShareLink: viaShareLink,
      travelBufferMinutes: travelBufferMinutes,
    );

    if (backendResult.code != 'ENDPOINT_UNAVAILABLE') {
      if (backendResult.success &&
          backendResult.status == 'joined' &&
          !backendResult.chatSystemEventLogged) {
        await _ensureActivityJoinSystemMessage(
          activityId: activity.id,
          joinedUid: uid,
          joinedName: userName,
          actorUid: uid,
          fallbackTitle: activity.title,
          seedParticipantIds: activity.participantIds,
        );
      }
      return backendResult;
    }

    // Fallback when new backend route is not yet deployed: run validated Firestore transaction
    final ok = await joinActivityDirectly(
      activityId: activity.id,
      uid: uid,
      userName: userName,
      userUsername: userUsername,
      userPhotoUrl: userPhotoUrl,
    );
    return ActivityActionResult(
      success: ok,
      code: ok ? 'JOINED' : 'JOIN_FAILED',
      status: ok ? 'joined' : null,
      message: ok ? 'Successfully joined activity.' : 'Could not join this activity. It may be full or unavailable.',
      allowWaitlist: activity.allowWaitlist,
    );
  }

  /// Validated invite-only join request (client pre-check + atomic backend enforcement)
  Future<ActivityActionResult> requestToJoinValidated({
    required ActivityModel activity,
    required String uid,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
    int travelBufferMinutes = ActivityScheduleValidator.defaultTravelBufferMinutes,
  }) async {
    if (activity.id.isEmpty || uid.isEmpty) {
      return const ActivityActionResult(
        success: false,
        code: 'INVALID_INPUT',
        message: 'Invalid activity or user session.',
      );
    }

    if (ActivityScheduleValidator.isTerminalStatus(activity.status) || activity.isExpired) {
      return const ActivityActionResult(
        success: false,
        code: 'ACTIVITY_UNAVAILABLE',
        message: 'This activity is no longer accepting join requests.',
      );
    }

    if (activity.hostId == uid || activity.coHostIds.contains(uid)) {
      return const ActivityActionResult(
        success: false,
        code: 'ALREADY_HOST',
        message: 'Hosts and co-hosts are already part of this activity.',
      );
    }

    final schedule = await getUserActiveScheduleActivities(uid);
    final conflict = ActivityScheduleValidator.findConflictingActivity(
      targetActivity: activity,
      userActivities: schedule.joinedAndHosted,
      pendingRequestActivities: schedule.pendingRequests,
      countPendingRequests: true,
      travelBufferMinutes: travelBufferMinutes,
    );
    if (conflict != null) {
      return ActivityActionResult(
        success: false,
        code: 'TIME_CONFLICT',
        message: 'You already have another activity scheduled during this time. Please choose a different activity.',
        conflictingActivityId: conflict.activityId,
        conflictingActivityTitle: conflict.title,
      );
    }

    final backendResult = await ActivityBackendService().requestToJoinActivity(
      activityId: activity.id,
      userName: userName,
      userUsername: userUsername,
      userPhotoUrl: userPhotoUrl,
      travelBufferMinutes: travelBufferMinutes,
    );

    if (backendResult.code != 'ENDPOINT_UNAVAILABLE') {
      if (backendResult.success && !backendResult.notificationDispatched) {
        if (activity.hostId != null &&
            activity.hostId!.isNotEmpty &&
            activity.hostId != uid) {
          await NotificationRepository().createNotification(
            NotificationModel(
              id: '',
              recipientId: activity.hostId!,
              type: NotificationTypes.joinRequest,
              title: 'New join request',
              body: '$userName requested to join ${activity.title}',
              createdAt: DateTime.now(),
              isRead: false,
              relatedActivityId: activity.id,
              relatedUserId: uid,
              actionType: NotificationTypes.joinRequest,
              senderId: uid,
              senderName: userName,
              senderPhotoUrl: userPhotoUrl,
              requestStatus: 'PENDING',
              eventKey: 'join_${activity.id}_$uid',
            ),
            docId: 'join_${activity.id}_$uid',
          );
        }
      }
      return backendResult;
    }

    final ok = await requestToJoinActivity(
      activityId: activity.id,
      uid: uid,
      userName: userName,
      userUsername: userUsername,
      userPhotoUrl: userPhotoUrl,
    );
    return ActivityActionResult(
      success: ok,
      code: ok ? 'REQUEST_SENT' : 'REQUEST_FAILED',
      status: ok ? 'pending' : null,
      message: ok ? 'Join request sent to host successfully!' : 'Could not send join request right now.',
    );
  }

  /// Validated leave/withdraw action synced with backend schedule locks
  Future<ActivityActionResult> leaveActivityValidated({
    required String activityId,
    required String uid,
    String? targetUid,
  }) async {
    final backendResult = await ActivityBackendService().leaveActivity(
      activityId: activityId,
      targetUid: targetUid,
    );
    if (backendResult.code != 'ENDPOINT_UNAVAILABLE') {
      return backendResult;
    }
    final ok = await removeParticipant(activityId, targetUid ?? uid);
    return ActivityActionResult(
      success: ok,
      code: ok ? 'LEFT' : 'LEAVE_FAILED',
      status: ok ? 'left' : null,
      message: ok ? 'Left activity successfully.' : 'Failed to leave activity.',
    );
  }

  /// Direct join an activity in Firestore with atomic validation
  Future<bool> joinActivityDirectly({
    required String activityId,
    required String uid,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
  }) async {
    if (activityId.isEmpty || uid.isEmpty) return false;

    try {
      final activityRef = _firestoreService.activitiesCollection.doc(activityId);
      final participantRef = activityRef.collection('participants').doc(uid);
      final conversationRef = _firestoreService.conversationsCollection.doc(activityId);

      return await _firestoreService.db.runTransaction<bool>((transaction) async {
        final activityDoc = await transaction.get(activityRef);
        if (!activityDoc.exists) {
          debugPrint('Cannot join: Activity $activityId does not exist.');
          return false;
        }

        final data = activityDoc.data() ?? {};
        final status = (data['status'] as String? ?? 'scheduled').toLowerCase();
        if (ActivityScheduleValidator.isTerminalStatus(status)) {
          debugPrint('Cannot join: Activity is $status.');
          return false;
        }

        // Check if activity expired by date or end timestamp
        final endTs = data['endTimestamp'] as Timestamp?;
        if (endTs != null && endTs.toDate().isBefore(DateTime.now())) {
          debugPrint('Cannot join: Activity has expired.');
          return false;
        }
        final dateTs = data['date'] as Timestamp?;
        final durationMinutes = (data['durationMinutes'] as num?)?.toInt() ?? 60;
        if (dateTs != null && dateTs.toDate().add(Duration(minutes: durationMinutes)).isBefore(DateTime.now())) {
          debugPrint('Cannot join: Activity date has passed.');
          return false;
        }

        final hostId = data['hostId'] as String? ?? '';
        final coHostIds = List<String>.from(data['coHostIds'] ?? []);
        if ((hostId.isNotEmpty && hostId == uid) || coHostIds.contains(uid)) {
          debugPrint('Host/co-host cannot join their own activity as duplicate participant.');
          return false;
        }

        final participantIds = List<String>.from(data['participantIds'] ?? []);
        if (participantIds.contains(uid)) {
          // Already joined -> idempotent success, do not increment player count
          debugPrint('User $uid is already a participant of activity $activityId.');
          return true;
        }

        final totalPlayers = data['totalPlayers'] as int? ?? 4;
        final joinedPlayers = data['joinedPlayers'] as int? ?? 1;
        if (joinedPlayers >= totalPlayers) {
          debugPrint('Cannot join: Activity $activityId is full ($joinedPlayers/$totalPlayers).');
          return false;
        }

        // Check conversation exists before updating it in transaction
        final convDoc = await transaction.get(conversationRef);

        // Perform writes
        transaction.set(participantRef, {
          'name': userName,
          'role': 'MEMBER',
          'skill': 'Intermediate',
          'avatarUrl': userPhotoUrl,
          'isHost': false,
          'joinedAt': FieldValue.serverTimestamp(),
        });

        transaction.update(activityRef, {
          'joinedPlayers': joinedPlayers + 1,
          'participantIds': FieldValue.arrayUnion([uid]),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (convDoc.exists) {
          transaction.update(conversationRef, {
            'participantIds': FieldValue.arrayUnion([uid]),
            'lastMessage': '$userName joined the group',
            'lastMessageTime': FieldValue.serverTimestamp(),
          });
        } else {
          final mergedPIds = <String>{...participantIds, uid}.toList();
          transaction.set(
            conversationRef,
            {
              'id': activityId,
              'activityId': activityId,
              'title': '${(data['title'] as String? ?? 'Activity')} Chat',
              'type': 'activity_group',
              'participantIds': mergedPIds,
              'lastMessage': '$userName joined the group',
              'lastMessageTime': FieldValue.serverTimestamp(),
              'createdAt': FieldValue.serverTimestamp(),
              'isActive': true,
            },
            SetOptions(merge: true),
          );
        }
        final sysMsgRef = conversationRef.collection('messages').doc();
        transaction.set(sysMsgRef, {
          'senderId': uid,
          'senderName': 'System',
          'text': '$userName joined the group',
          'type': 'system',
          'eventType': 'user_joined',
          'targetUid': uid,
          'deliveredTo': [uid],
          'readBy': [uid],
          'createdAt': FieldValue.serverTimestamp(),
        });

        return true;
      });
    } catch (e) {
      debugPrint('Error joining activity directly: $e');
      return false;
    }
  }

  /// Leave an activity (uses backend schedule lock release with local fallback)
  Future<bool> leaveActivity(String activityId, String uid) async {
    if (activityId.isEmpty || uid.isEmpty) return false;
    final res = await leaveActivityValidated(activityId: activityId, uid: uid);
    return res.success;
  }

  /// Create a new activity in Firestore
  Future<String?> createActivity({
    required ActivityModel activity,
    required String hostUid,
    required String hostName,
    required String hostUsername,
    String? hostPhotoUrl,
  }) async {
    try {
      final docRef = _firestoreService.activitiesCollection.doc();
      final String activityId = docRef.id;

      final updatedActivity = activity.copyWith(
        id: activityId,
        hostId: hostUid,
        hostName: hostName,
        hostUsername: hostUsername,
        hostPhotoUrl: hostPhotoUrl,
        joinedPlayers: 1,
        participantIds: [hostUid],
      );

      final batch = _firestoreService.db.batch();

      // 1. Create main activity document
      batch.set(docRef, updatedActivity.toFirestore());

      // 2. Add host as first participant in subcollection
      final participantRef = docRef.collection('participants').doc(hostUid);
      batch.set(participantRef, {
        'name': hostName,
        'role': 'HOST',
        'skill': updatedActivity.skillLevel.label,
        'avatarUrl': hostPhotoUrl,
        'isHost': true,
        'joinedAt': FieldValue.serverTimestamp(),
      });

      // 3. Automatically create associated temporary group conversation in Firestore
      final conversationRef = _firestoreService.db.collection('conversations').doc(activityId);
      batch.set(conversationRef, {
        'id': activityId,
        'activityId': activityId,
        'title': '${updatedActivity.title} Chat',
        'type': 'activity_group',
        'participantIds': [hostUid],
        'lastMessage': '$hostName created this activity group',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'isActive': true,
      });

      final createdSysMsgRef = conversationRef.collection('messages').doc();
      batch.set(createdSysMsgRef, {
        'senderId': hostUid,
        'senderName': 'System',
        'text': '$hostName created this activity group',
        'type': 'system',
        'eventType': 'group_created',
        'deliveredTo': [hostUid],
        'readBy': [hostUid],
        'createdAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();
      debugPrint('Successfully created activity "$activityId" in Firestore');
      return activityId;
    } catch (e) {
      debugPrint('Error creating activity in Firestore: $e');
      rethrow;
    }
  }

  /// Submit a request to join an activity with validation
  Future<bool> requestToJoinActivity({
    required String activityId,
    required String uid,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
  }) async {
    if (activityId.isEmpty || uid.isEmpty) return false;

    try {
      final activityDoc = await _firestoreService.activitiesCollection.doc(activityId).get();
      if (!activityDoc.exists) return false;

      final data = activityDoc.data() ?? {};
      final status = (data['status'] as String? ?? 'scheduled').toLowerCase();
      if (ActivityScheduleValidator.isTerminalStatus(status)) {
        debugPrint('Cannot request: Activity is $status.');
        return false;
      }

      final hostId = data['hostId'] as String? ?? '';
      final coHostIds = List<String>.from(data['coHostIds'] ?? []);
      if (hostId == uid || coHostIds.contains(uid)) {
        debugPrint('Host/co-host cannot request to join their own activity.');
        return false;
      }

      final participantIds = List<String>.from(data['participantIds'] ?? []);
      if (participantIds.contains(uid)) {
        debugPrint('User is already a participant.');
        return false;
      }

      final totalPlayers = data['totalPlayers'] as int? ?? 4;
      final joinedPlayers = data['joinedPlayers'] as int? ?? 1;
      if (joinedPlayers >= totalPlayers) {
        debugPrint('Cannot request: Activity is full.');
        return false;
      }

      final reqDocRef = _firestoreService.activitiesCollection
          .doc(activityId)
          .collection('requests')
          .doc(uid);

      await reqDocRef.set({
        'activityId': activityId,
        'status': 'pending',
        'userName': userName,
        'userUsername': userUsername,
        'userPhotoUrl': userPhotoUrl,
        'requestedAt': FieldValue.serverTimestamp(),
      });

      // Dispatch deterministic join-request notification to host (prevents duplicates on repeat requests)
      final actTitle = data['title'] as String? ?? 'Activity';
      if (hostId.isNotEmpty && hostId != uid) {
        await NotificationRepository().createNotification(
          NotificationModel(
            id: '',
            recipientId: hostId,
            type: 'join_request',
            title: 'New join request',
            body: '$userName requested to join $actTitle',
            createdAt: DateTime.now(),
            isRead: false,
            relatedActivityId: activityId,
            senderId: uid,
            senderName: userName,
            senderPhotoUrl: userPhotoUrl,
            requestStatus: 'PENDING',
          ),
          docId: 'join_${activityId}_$uid',
        );
      }

      debugPrint('Successfully submitted join request for activity "$activityId" by user "$uid"');
      return true;
    } catch (e) {
      debugPrint('Error submitting join request: $e');
      return false;
    }
  }

  /// Stream of pending join requests for an activity
  Stream<List<ActivityRequestModel>> watchActivityRequests(String activityId) {
    return _firestoreService.activitiesCollection
        .doc(activityId)
        .collection('requests')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => ActivityRequestModel.fromFirestore(doc)).toList();
    }).handleError((error) {
      debugPrint('Error watching activity requests: $error');
      return <ActivityRequestModel>[];
    });
  }

  /// Host or co-host accepts or rejects a join request with capacity & overlap validation
  Future<bool> respondToJoinRequest({
    required String activityId,
    required ActivityRequestModel request,
    required bool accept,
  }) async {
    if (activityId.isEmpty || request.uid.isEmpty) return false;

    try {
      final backendResult = await ActivityBackendService().respondToJoinRequest(
        activityId: activityId,
        targetUid: request.uid,
        accept: accept,
        userName: request.userName,
        userPhotoUrl: request.userPhotoUrl,
      );
      if (backendResult.code != 'ENDPOINT_UNAVAILABLE') {
        if (backendResult.success) {
          if (accept && !backendResult.chatSystemEventLogged) {
            await _ensureActivityJoinSystemMessage(
              activityId: activityId,
              joinedUid: request.uid,
              joinedName: request.userName,
              actorUid: FirebaseAuth.instance.currentUser?.uid ?? request.uid,
            );
          }
          if (!backendResult.notificationDispatched) {
            final activityDoc = await _firestoreService.activitiesCollection.doc(activityId).get();
            final actTitle = activityDoc.data()?['title'] as String? ?? 'Activity';
            final outcomeKey = 'resp_${activityId}_${request.uid}_${accept ? 'accepted' : 'rejected'}';
            await NotificationRepository().createNotification(
              NotificationModel(
                id: '',
                recipientId: request.uid,
                type: accept ? NotificationTypes.requestAccepted : NotificationTypes.requestRejected,
                title: accept ? 'Request accepted!' : 'Request declined',
                body: accept
                    ? 'Your request to join $actTitle was accepted.'
                    : 'Your request to join $actTitle was declined.',
                createdAt: DateTime.now(),
                isRead: false,
                relatedActivityId: activityId,
                relatedUserId: request.uid,
                actionType: accept ? NotificationTypes.requestAccepted : NotificationTypes.requestRejected,
                senderId: FirebaseAuth.instance.currentUser?.uid,
                requestStatus: accept ? 'APPROVED' : 'DECLINED',
                eventKey: outcomeKey,
              ),
              docId: outcomeKey,
            );
          }
        }
        return backendResult.success;
      }

      final reqDocRef = _firestoreService.activitiesCollection
          .doc(activityId)
          .collection('requests')
          .doc(request.uid);

      if (!accept) {
        await reqDocRef.set({'status': 'rejected'}, SetOptions(merge: true));
        final activityDoc = await _firestoreService.activitiesCollection.doc(activityId).get();
        final actTitle = activityDoc.data()?['title'] as String? ?? 'Activity';
        final outcomeKey = 'resp_${activityId}_${request.uid}_rejected';

        await NotificationRepository().createNotification(
          NotificationModel(
            id: '',
            recipientId: request.uid,
            type: NotificationTypes.requestRejected,
            title: 'Request declined',
            body: 'Your request to join $actTitle was declined.',
            createdAt: DateTime.now(),
            isRead: false,
            relatedActivityId: activityId,
            relatedUserId: request.uid,
            actionType: NotificationTypes.requestRejected,
            senderId: FirebaseAuth.instance.currentUser?.uid,
            requestStatus: 'DECLINED',
            eventKey: outcomeKey,
          ),
          docId: outcomeKey,
        );
        return true;
      }

      final activityRef = _firestoreService.activitiesCollection.doc(activityId);
      final participantRef = activityRef.collection('participants').doc(request.uid);
      final conversationRef = _firestoreService.conversationsCollection.doc(activityId);

      final accepted = await _firestoreService.db.runTransaction<bool>((transaction) async {
        final activityDoc = await transaction.get(activityRef);
        if (!activityDoc.exists) return false;

        final data = activityDoc.data() ?? {};
        final participantIds = List<String>.from(data['participantIds'] ?? []);
        final totalPlayers = data['totalPlayers'] as int? ?? 4;
        final joinedPlayers = data['joinedPlayers'] as int? ?? 1;

        if (participantIds.contains(request.uid)) {
          transaction.set(reqDocRef, {'status': 'accepted'}, SetOptions(merge: true));
          return true;
        }

        if (joinedPlayers >= totalPlayers) {
          debugPrint('Cannot approve join request: Activity is already full.');
          return false;
        }

        final convDoc = await transaction.get(conversationRef);

        transaction.set(reqDocRef, {'status': 'accepted'}, SetOptions(merge: true));
        transaction.set(participantRef, {
          'name': request.userName,
          'role': 'MEMBER',
          'skill': 'Intermediate',
          'avatarUrl': request.userPhotoUrl,
          'isHost': false,
          'joinedAt': FieldValue.serverTimestamp(),
        });
        transaction.update(activityRef, {
          'joinedPlayers': joinedPlayers + 1,
          'participantIds': FieldValue.arrayUnion([request.uid]),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        final hostActor = FirebaseAuth.instance.currentUser?.uid ?? request.uid;
        if (convDoc.exists) {
          transaction.update(conversationRef, {
            'participantIds': FieldValue.arrayUnion([request.uid]),
            'lastMessage': '${request.userName} joined the group',
            'lastMessageTime': FieldValue.serverTimestamp(),
          });
        } else {
          final mergedPIds = <String>{...participantIds, request.uid, hostActor}.toList();
          transaction.set(
            conversationRef,
            {
              'id': activityId,
              'activityId': activityId,
              'title': '${(data['title'] as String? ?? 'Activity')} Chat',
              'type': 'activity_group',
              'participantIds': mergedPIds,
              'lastMessage': '${request.userName} joined the group',
              'lastMessageTime': FieldValue.serverTimestamp(),
              'createdAt': FieldValue.serverTimestamp(),
              'isActive': true,
            },
            SetOptions(merge: true),
          );
        }
        final sysMsgRef = conversationRef.collection('messages').doc();
        transaction.set(sysMsgRef, {
          'senderId': hostActor,
          'senderName': 'System',
          'text': '${request.userName} joined the group',
          'type': 'system',
          'eventType': 'user_joined',
          'targetUid': request.uid,
          'deliveredTo': [hostActor],
          'readBy': [hostActor],
          'createdAt': FieldValue.serverTimestamp(),
        });
        return true;
      });

      if (accepted) {
        final activityDoc = await _firestoreService.activitiesCollection.doc(activityId).get();
        final actTitle = activityDoc.data()?['title'] as String? ?? 'Activity';
        final outcomeKey = 'resp_${activityId}_${request.uid}_accepted';

        await NotificationRepository().createNotification(
          NotificationModel(
            id: '',
            recipientId: request.uid,
            type: NotificationTypes.requestAccepted,
            title: 'Request accepted!',
            body: 'Your request to join $actTitle was accepted.',
            createdAt: DateTime.now(),
            isRead: false,
            relatedActivityId: activityId,
            relatedUserId: request.uid,
            actionType: NotificationTypes.requestAccepted,
            senderId: FirebaseAuth.instance.currentUser?.uid,
            requestStatus: 'APPROVED',
            eventKey: outcomeKey,
          ),
          docId: outcomeKey,
        );
      }

      return accepted;
    } catch (e) {
      debugPrint('Error responding to join request: $e');
      return false;
    }
  }

  /// Stream of real participants for an activity
  Stream<List<PlayerModel>> watchActivityParticipants(String activityId) {
    return _firestoreService.activitiesCollection
        .doc(activityId)
        .collection('participants')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => PlayerModel.fromFirestore(doc)).toList();
    }).handleError((error) {
      debugPrint('Error watching activity participants: $error');
      return <PlayerModel>[];
    });
  }

  /// Remove a participant from an activity atomically
  Future<bool> removeParticipant(String activityId, String playerId) async {
    if (activityId.isEmpty || playerId.isEmpty) return false;

    try {
      final activityRef = _firestoreService.activitiesCollection.doc(activityId);
      final participantRef = activityRef.collection('participants').doc(playerId);
      final conversationRef = _firestoreService.conversationsCollection.doc(activityId);

      return await _firestoreService.db.runTransaction<bool>((transaction) async {
        final activityDoc = await transaction.get(activityRef);
        if (!activityDoc.exists) return false;

        final data = activityDoc.data() ?? {};
        final hostId = data['hostId'] as String? ?? '';
        final coHostIds = List<String>.from(data['coHostIds'] ?? []);
        if ((hostId.isNotEmpty && hostId == playerId) || coHostIds.contains(playerId)) {
          debugPrint('Host/co-host participation cannot be removed through removeParticipant.');
          return false;
        }

        final participantIds = List<String>.from(data['participantIds'] ?? []);
        if (!participantIds.contains(playerId)) {
          debugPrint('Participant $playerId is already not in activity $activityId.');
          return true;
        }

        final currentJoined = data['joinedPlayers'] as int? ?? 1;
        final newJoined = (currentJoined - 1).clamp(0, 9999);

        final participantDoc = await transaction.get(participantRef);
        final playerName = (participantDoc.data()?['name'] as String?)?.trim().isNotEmpty == true
            ? (participantDoc.data()!['name'] as String).trim()
            : 'A member';
        final convDoc = await transaction.get(conversationRef);

        transaction.delete(participantRef);
        transaction.update(activityRef, {
          'joinedPlayers': newJoined,
          'participantIds': FieldValue.arrayRemove([playerId]),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (convDoc.exists) {
          transaction.update(conversationRef, {
            'participantIds': FieldValue.arrayRemove([playerId]),
            'lastMessage': '$playerName left the group',
            'lastMessageTime': FieldValue.serverTimestamp(),
          });
          final actorUid = FirebaseAuth.instance.currentUser?.uid ?? playerId;
          final sysMsgRef = conversationRef.collection('messages').doc();
          transaction.set(sysMsgRef, {
            'senderId': actorUid,
            'senderName': 'System',
            'text': '$playerName left the group',
            'type': 'system',
            'eventType': 'user_left',
            'deliveredTo': [actorUid],
            'readBy': [actorUid],
            'createdAt': FieldValue.serverTimestamp(),
          });
        }

        return true;
      });
    } catch (e) {
      debugPrint('Transaction remove participant failed: $e');
      return false;
    }
  }

  /// Delete activity from Firestore (host only, notifies participants, preserves bookings)
  Future<bool> deleteActivity(String activityId) async {
    if (activityId.isEmpty) return false;

    try {
      final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final docRef = _firestoreService.activitiesCollection.doc(activityId);
      final docSnap = await docRef.get();
      if (!docSnap.exists) {
        debugPrint('Activity "$activityId" already deleted or does not exist.');
        return true;
      }

      final data = docSnap.data() ?? {};
      final hostId = data['hostId'] as String? ?? '';
      if (currentUid.isNotEmpty && hostId.isNotEmpty && hostId != currentUid) {
        debugPrint('Unauthorized: user "$currentUid" is not host "$hostId" of activity "$activityId".');
        return false;
      }

      // Notify non-host participants before deletion (deterministic IDs prevent duplicates)
      final participantIds = List<String>.from(data['participantIds'] ?? []);
      final title = data['title'] as String? ?? 'Activity';
      for (final pId in participantIds) {
        if (pId.isNotEmpty && pId != hostId) {
          try {
            final cancelKey = 'cancel_${activityId}_$pId';
            await NotificationRepository().createNotification(
              NotificationModel(
                id: '',
                recipientId: pId,
                type: NotificationTypes.activityCancelled,
                title: 'Activity Cancelled',
                body: '$title has been cancelled by the host.',
                createdAt: DateTime.now(),
                isRead: false,
                relatedActivityId: activityId,
                actionType: NotificationTypes.activityCancelled,
                senderId: hostId.isNotEmpty ? hostId : currentUid,
                eventKey: cancelKey,
              ),
              docId: cancelKey,
            );
          } catch (notifErr) {
            debugPrint('Failed to dispatch cancellation notification to $pId: $notifErr');
          }
        }
      }

      // Close associated activity group chat cleanly
      await _firestoreService.conversationsCollection
          .doc(activityId)
          .update({
            'isActive': false,
            'lastMessage': '$title was cancelled by the host',
            'lastMessageTime': FieldValue.serverTimestamp(),
          })
          .catchError((_) {});

      await docRef.delete();
      debugPrint('Successfully deleted activity "$activityId" from Firestore');
      return true;
    } catch (e) {
      debugPrint('Error deleting activity from Firestore: $e');
      return false;
    }
  }

  /// Ensures a centered "`<name>` joined the group" system pill is written once into
  /// the activity's group conversation even if the remote backend has not yet deployed it.
  Future<void> _ensureActivityJoinSystemMessage({
    required String activityId,
    required String joinedUid,
    required String joinedName,
    required String actorUid,
    String? fallbackTitle,
    List<String>? seedParticipantIds,
  }) async {
    if (activityId.isEmpty || joinedUid.isEmpty || actorUid.isEmpty) return;
    try {
      var displayName = joinedName.trim();
      if (displayName.isEmpty ||
          displayName.toLowerCase() == 'user' ||
          displayName.toLowerCase() == 'player') {
        final userDoc = await _firestoreService.usersCollection.doc(joinedUid).get();
        final fetchedName = (userDoc.data()?['name'] as String?) ??
            (userDoc.data()?['displayName'] as String?) ??
            '';
        if (fetchedName.trim().isNotEmpty) {
          displayName = fetchedName.trim();
        } else if (displayName.isEmpty) {
          displayName = 'A player';
        }
      }

      final systemText = '$displayName joined the group';
      final conversationRef = _firestoreService.conversationsCollection.doc(activityId);
      final convDoc = await conversationRef.get();

      if (!convDoc.exists) {
        String title = (fallbackTitle ?? '').trim();
        final pIds = <String>{...?seedParticipantIds, joinedUid, actorUid};
        if (title.isEmpty || seedParticipantIds == null) {
          final actDoc = await _firestoreService.activitiesCollection.doc(activityId).get();
          final actData = actDoc.data() ?? {};
          if (title.isEmpty) {
            title = (actData['title'] as String? ?? 'Activity').trim();
          }
          final rawIds = actData['participantIds'];
          if (rawIds is List) {
            for (final id in rawIds) {
              if (id is String && id.isNotEmpty) pIds.add(id);
            }
          }
        }
        await conversationRef.set(
          {
            'id': activityId,
            'activityId': activityId,
            'title': '${title.isEmpty ? 'Activity' : title} Chat',
            'type': 'activity_group',
            'participantIds': pIds.toList(),
            'lastMessage': systemText,
            'lastMessageTime': FieldValue.serverTimestamp(),
            'createdAt': FieldValue.serverTimestamp(),
            'isActive': true,
          },
          SetOptions(merge: true),
        );
      } else {
        await conversationRef.update({
          'participantIds': FieldValue.arrayUnion([joinedUid, actorUid]),
          'lastMessage': systemText,
          'lastMessageTime': FieldValue.serverTimestamp(),
        });
      }

      final recentSnap = await conversationRef
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(10)
          .get();
      final now = DateTime.now();
      for (final doc in recentSnap.docs) {
        final data = doc.data();
        if (data['type'] == 'system' && data['eventType'] == 'user_joined') {
          final sameTarget =
              data['targetUid'] == joinedUid || data['text'] == systemText;
          if (!sameTarget) continue;
          final ts = data['createdAt'];
          if (ts is Timestamp &&
              now.difference(ts.toDate()).inSeconds.abs() <= 60) {
            return;
          }
        }
      }

      await conversationRef.collection('messages').add({
        'senderId': actorUid,
        'senderName': 'System',
        'text': systemText,
        'type': 'system',
        'eventType': 'user_joined',
        'targetUid': joinedUid,
        'deliveredTo': [actorUid],
        'readBy': [actorUid],
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Failed to ensure activity join system message: $e');
    }
  }

  /// Update an existing activity document in Firestore and notify joined participants of key changes
  Future<bool> updateActivity(
    ActivityModel activity, {
    ActivityModel? previousActivity,
  }) async {
    try {
      final docRef = _firestoreService.activitiesCollection.doc(activity.id);
      ActivityModel? prev = previousActivity;
      List<String> participantIds = List<String>.from(activity.participantIds ?? const []);
      String hostId = activity.hostId ?? '';

      if (prev == null || participantIds.isEmpty) {
        final existingSnap = await docRef.get();
        if (existingSnap.exists) {
          final existingModel = ActivityModel.fromFirestore(
            existingSnap,
            currentUid: FirebaseAuth.instance.currentUser?.uid,
          );
          prev ??= existingModel;
          if (participantIds.isEmpty) {
            participantIds = List<String>.from(existingModel.participantIds ?? const []);
          }
          if (hostId.isEmpty) {
            hostId = existingModel.hostId ?? '';
          }
        }
      }

      await docRef.update(activity.toFirestore());
      debugPrint('Successfully updated activity "${activity.id}" in Firestore');

      final changedFields = <String>[];
      if (prev != null) {
        if (prev.date != activity.date ||
            prev.durationMinutes != activity.durationMinutes ||
            prev.subtitle != activity.subtitle) {
          changedFields.add('schedule');
        }
        if ((prev.venueName ?? '') != (activity.venueName ?? '') ||
            (prev.venueLocation ?? '') != (activity.venueLocation ?? '')) {
          changedFields.add('venue');
        }
        if (prev.pricePerPerson != activity.pricePerPerson) {
          changedFields.add('price');
        }
        if (prev.note.trim() != activity.note.trim()) {
          changedFields.add('note');
        }
        if (prev.title.trim() != activity.title.trim()) {
          changedFields.add('title');
        }
      }

      if (changedFields.isNotEmpty) {
        final actorUid = FirebaseAuth.instance.currentUser?.uid ?? hostId;
        final recipients = participantIds
            .where((id) => id.isNotEmpty && id != actorUid && id != hostId)
            .toSet()
            .toList();

        if (recipients.isNotEmpty) {
          final summary = _formatUpdateSummary(changedFields, activity);
          final versionKey = DateTime.now().millisecondsSinceEpoch.toString();
          final backendOk = await ActivityBackendService().notifyActivityUpdated(
            activityId: activity.id,
            changedFields: changedFields,
            summary: summary,
            title: activity.title,
            updateVersion: versionKey,
            participantIds: recipients,
          );

          if (!backendOk) {
            for (final pId in recipients) {
              final docId = 'upd_${activity.id}_${versionKey}_$pId';
              await NotificationRepository().createNotification(
                NotificationModel(
                  id: '',
                  recipientId: pId,
                  type: NotificationTypes.activityUpdated,
                  title: '${activity.title} updated',
                  body: summary,
                  createdAt: DateTime.now(),
                  isRead: false,
                  relatedActivityId: activity.id,
                  actionType: NotificationTypes.activityUpdated,
                  senderId: actorUid,
                  eventKey: docId,
                ),
                docId: docId,
              );
            }
          }
        }
      }

      return true;
    } catch (e) {
      debugPrint('Error updating activity in Firestore: $e');
      return false;
    }
  }

  String _formatUpdateSummary(List<String> changedFields, ActivityModel activity) {
    final labels = <String>[];
    if (changedFields.contains('schedule')) labels.add('date & time');
    if (changedFields.contains('venue')) labels.add('venue');
    if (changedFields.contains('price')) labels.add('price');
    if (changedFields.contains('note')) labels.add('note');
    if (changedFields.contains('title')) labels.add('details');
    final joined = labels.isEmpty ? 'details' : labels.join(', ');
    final venueSuffix = (activity.venueName != null && activity.venueName!.isNotEmpty)
        ? ' · ${activity.venueName}'
        : '';
    return 'Host updated $joined for ${activity.title}$venueSuffix.';
  }
}
