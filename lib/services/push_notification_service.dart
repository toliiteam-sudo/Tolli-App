import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import '../controllers/activities_controller.dart';
import '../controllers/notification_controller.dart';
import '../models/activity_model.dart';
import '../models/notification_model.dart';
import '../modules/chat/presenters/chat_hub_presenter.dart';
import '../repositories/activity_repository.dart';
import '../utils/app_transitions.dart';
import '../views/activity_detail_screen.dart';
import '../views/community_chat_screen.dart';
import '../views/notifications_screen.dart';
import 'activity_backend_service.dart';
import 'deep_link_service.dart';
import 'firestore_service.dart';

/// Top-level background FCM handler required by Firebase Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  debugPrint('[PushNotificationService] Background message: ${message.messageId}');
}

class PushNotificationService {
  static final PushNotificationService _instance = PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  static PushNotificationService get instance => _instance;

  PushNotificationService._internal();

  static const String androidChannelId = 'tolii_high_importance_channel';
  static const String androidChannelName = 'TOLII Activity & Chat Alerts';
  static const String androidChannelDescription =
      'Real-time updates for activities, join requests, and group chats.';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<String>? _tokenRefreshSub;
  final Map<String, DateTime> _recentAlertTimestamps = {};

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      // 1. Initialize local notifications plugin + high-importance Android channel
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final payloadStr = response.payload;
          if (payloadStr != null && payloadStr.isNotEmpty) {
            try {
              final decoded = jsonDecode(payloadStr);
              if (decoded is Map<String, dynamic>) {
                unawaited(handleNotificationTapPayload(decoded));
              }
            } catch (_) {}
          }
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            androidChannelId,
            androidChannelName,
            description: androidChannelDescription,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            showBadge: true,
          ),
        );
        await androidPlugin.requestNotificationsPermission();
      }

      // 2. Request Firebase Messaging permissions & configure foreground display
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // 3. Listen to foreground FCM messages -> show OS heads-up notification
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final data = message.data;
        final title = message.notification?.title ??
            (data['title']?.toString() ?? 'TOLII');
        final body = message.notification?.body ??
            (data['body']?.toString() ?? '');
        if (title.isEmpty && body.isEmpty) return;

        unawaited(
          showLocalNotification(
            uniqueKey: message.messageId ??
                data['notificationId']?.toString() ??
                '${DateTime.now().millisecondsSinceEpoch}',
            title: title,
            body: body,
            payload: data,
          ),
        );
      });

      // 4. Listen to notification taps from background / terminated state
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        unawaited(handleNotificationTapPayload(message.data));
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        Future.delayed(const Duration(milliseconds: 500), () {
          unawaited(handleNotificationTapPayload(initialMsg.data));
        });
      }

      // 5. Sync device FCM token for authenticated user
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user != null) {
          unawaited(_syncFcmToken(user.uid));
        }
      });
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        unawaited(_syncFcmToken(currentUser.uid));
      }

      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null && uid.isNotEmpty) {
          unawaited(_saveTokenToBackendAndFirestore(uid, newToken));
        }
      });
    } catch (e) {
      debugPrint('[PushNotificationService] Init skipped/error: $e');
    }
  }

  Future<void> _syncFcmToken(String uid) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveTokenToBackendAndFirestore(uid, token);
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Token sync warning: $e');
    }
  }

  Future<void> _saveTokenToBackendAndFirestore(String uid, String token) async {
    try {
      final userRef = FirestoreService.instance.usersCollection.doc(uid);
      await userRef.set(
        {
          'uid': uid,
          'fcmTokens': FieldValue.arrayUnion([token]),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      await userRef.collection('fcmTokens').doc(token).set(
        {
          'token': token,
          'platform': 'android',
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('[PushNotificationService] Firestore token write warning: $e');
    }

    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken != null && idToken.isNotEmpty) {
        await http
            .post(
              Uri.parse('${ActivityBackendService.baseUrl}/api/notifications/register-token'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $idToken',
              },
              body: jsonEncode({'token': token, 'platform': 'android'}),
            )
            .timeout(const Duration(seconds: 8));
      }
    } catch (_) {}
  }

  /// Displays a mobile system-tray / heads-up notification unless suppressed by active chat room.
  Future<void> showLocalNotification({
    required String uniqueKey,
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    if (!_initialized) return;

    final data = payload ?? const <String, dynamic>{};
    final type = data['type']?.toString() ?? '';
    final roomId = data['relatedChatRoomId']?.toString() ??
        (type == NotificationTypes.chatMessage
            ? data['relatedActivityId']?.toString()
            : data['relatedCommunityId']?.toString()) ??
        '';
    final isActGroup = data['isActivityGroup'] == true ||
        data['isActivityGroup']?.toString() == 'true' ||
        type == NotificationTypes.chatMessage;

    final activeRoom = NotificationController.instance.activeChatRoomId;
    if (activeRoom != null &&
        activeRoom.isNotEmpty &&
        activeRoom == roomId &&
        NotificationController.instance.activeChatIsActivityGroup == isActGroup) {
      return;
    }

    try {
      final notifDocId = data['notificationId']?.toString().trim() ?? '';
      final effectiveKey = notifDocId.isNotEmpty ? notifDocId : uniqueKey;
      final dedupSignature = '$effectiveKey|$title|$body';
      final now = DateTime.now();
      _recentAlertTimestamps.removeWhere(
        (_, ts) => now.difference(ts).inSeconds > 15,
      );
      final prev = _recentAlertTimestamps[dedupSignature];
      if (prev != null && now.difference(prev).inSeconds <= 12) {
        return;
      }
      _recentAlertTimestamps[dedupSignature] = now;

      final int notifIntId = effectiveKey.hashCode & 0x7fffffff;
      final androidDetails = AndroidNotificationDetails(
        androidChannelId,
        androidChannelName,
        channelDescription: androidChannelDescription,
        importance: Importance.max,
        priority: Priority.high,
        color: const Color(0xFF063E9E),
        styleInformation: BigTextStyleInformation(body),
        groupKey: roomId.isNotEmpty ? 'tolii_room_$roomId' : 'tolii_alerts',
        ticker: title,
      );
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      await _localNotifications.show(
        notifIntId,
        title,
        body,
        NotificationDetails(android: androidDetails, iOS: darwinDetails),
        payload: jsonEncode(data),
      );
    } catch (e) {
      debugPrint('[PushNotificationService] showLocalNotification error: $e');
    }
  }

  Future<void> showForNotificationModel(NotificationModel model) async {
    await showLocalNotification(
      uniqueKey: '${model.deduplicationKey}_${model.messageCount}',
      title: model.title,
      body: model.body,
      payload: {
        'notificationId': model.id,
        'type': model.type,
        'relatedActivityId': model.relatedActivityId,
        'relatedCommunityId': model.relatedCommunityId,
        'relatedChatRoomId': model.effectiveChatRoomId,
        'chatRoomTitle': model.chatRoomTitle,
        'isActivityGroup': model.isActivityGroup,
      },
    );
  }

  /// Routes taps on OS tray notifications straight to the matching chat room or activity.
  Future<void> handleNotificationTapPayload(Map<String, dynamic> data) async {
    final nav = DeepLinkService.instance.navigatorKey.currentState;
    if (nav == null) return;

    final notificationId = data['notificationId']?.toString() ?? '';
    if (notificationId.isNotEmpty) {
      unawaited(NotificationController.instance.markAsRead(notificationId));
    }

    final type = data['type']?.toString() ?? '';
    final isChat = type == NotificationTypes.chatMessage ||
        type == NotificationTypes.communityChat;

    if (isChat) {
      final roomId = data['relatedChatRoomId']?.toString() ??
          (type == NotificationTypes.chatMessage
              ? data['relatedActivityId']?.toString()
              : data['relatedCommunityId']?.toString()) ??
          '';
      if (roomId.isNotEmpty) {
        final isActivityGroup = data['isActivityGroup'] == true ||
            data['isActivityGroup']?.toString() == 'true' ||
            type == NotificationTypes.chatMessage;
        unawaited(
          NotificationController.instance.markRoomNotificationsAsRead(
            roomId,
            isActivityGroup: isActivityGroup,
          ),
        );
        final catalogItem = ChatHubPresenter.discoverAndLocalCatalog[roomId];
        final rawTitle = data['chatRoomTitle']?.toString() ??
            catalogItem?.title ??
            (isActivityGroup ? 'Activity Chat' : 'Community Chat');
        final cleanTitle =
            rawTitle.replaceAll(RegExp(r'\s*\(\d+ new messages\)$'), '');
        final initials = cleanTitle.trim().isNotEmpty
            ? cleanTitle
                .trim()
                .substring(0, cleanTitle.trim().length >= 2 ? 2 : 1)
                .toUpperCase()
            : (isActivityGroup ? 'AC' : 'CM');

        nav.push(
          AppTransitions.slidePageRoute(
            CommunityChatScreen(
              communityId: roomId,
              title: cleanTitle,
              membersCount: catalogItem?.membersCount ??
                  (isActivityGroup ? 'Activity Group' : 'Community'),
              avatarInitials: catalogItem?.avatarInitials ?? initials,
              isActivityGroup: isActivityGroup,
            ),
          ),
        );
        return;
      }
    }

    final activityId = data['relatedActivityId']?.toString() ?? '';
    if (activityId.isNotEmpty) {
      final actCtrl = ActivitiesController();
      final cached = [...actCtrl.userActivities, ...actCtrl.activities]
          .where((a) => a.id == activityId)
          .toList();
      ActivityModel? act = cached.isNotEmpty ? cached.first : null;
      act ??= await ActivityRepository().getActivityById(activityId);
      if (act != null) {
        nav.push(
          AppTransitions.slidePageRoute(ActivityDetailScreen(activity: act)),
        );
        return;
      }
    }

    nav.push(
      AppTransitions.slidePageRoute(const NotificationsScreen()),
    );
  }

  void dispose() {
    _authSub?.cancel();
    _tokenRefreshSub?.cancel();
  }
}
