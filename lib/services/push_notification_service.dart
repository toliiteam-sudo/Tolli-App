import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../controllers/activities_controller.dart';
import '../controllers/auth_controller.dart';
import '../controllers/notification_controller.dart';
import '../models/activity_model.dart';
import '../models/notification_model.dart';
import '../modules/chat/presenters/chat_hub_presenter.dart';
import '../modules/notifications/services/notifications_api_service.dart';
import '../repositories/activity_repository.dart';
import '../utils/app_transitions.dart';
import '../views/activity_detail_screen.dart';
import '../views/community_chat_screen.dart';
import '../views/notifications_screen.dart';
import 'deep_link_service.dart';

/// Top-level background FCM handler required by Firebase Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  debugPrint(
      '[PushNotificationService] Background message: ${message.messageId}');
}

class PushNotificationService {
  static final PushNotificationService _instance =
      PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  static PushNotificationService get instance => _instance;

  PushNotificationService._internal();

  static const String androidChannelId = 'tolii_high_importance_channel';
  static const String androidChannelName = 'TOLII Activity & Chat Alerts';
  static const String androidChannelDescription =
      'Real-time updates for activities, join requests, and group chats.';

  static const String chatChannelId = 'tolii_chat_channel';
  static const String bookingChannelId = 'tolii_booking_channel';
  static const String activityChannelId = 'tolii_activity_channel';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  NotificationsApiService _apiService = NotificationsApiService();

  bool _initialized = false;
  String? _currentFcmToken;
  String? _lastSyncedUserId;
  StreamSubscription<String>? _tokenRefreshSub;
  final Map<String, DateTime> _recentAlertTimestamps = {};

  String? get currentFcmToken => _currentFcmToken;

  @visibleForTesting
  void setApiServiceForTest(NotificationsApiService apiService) {
    _apiService = apiService;
  }

  String get _currentPlatform {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    return 'android';
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      const androidInit = AndroidInitializationSettings('ic_stat_tolii');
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
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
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
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            chatChannelId,
            'Messages & Group Chats',
            description: 'Direct messages, activity chats, and community updates.',
            importance: Importance.high,
            playSound: true,
            enableVibration: true,
            showBadge: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            bookingChannelId,
            'Bookings & Offers',
            description: 'Confirmed venue bookings, reminders, and TOLII offers.',
            importance: Importance.high,
            playSound: true,
            enableVibration: true,
            showBadge: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            activityChannelId,
            'Activities & Invitations',
            description: 'Invitations, join requests, and schedule updates.',
            importance: Importance.high,
            playSound: true,
            enableVibration: true,
            showBadge: true,
          ),
        );
        await androidPlugin.requestNotificationsPermission();
      }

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

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final data = message.data;
        final title =
            message.notification?.title ?? (data['title']?.toString() ?? 'TOLII');
        final body =
            message.notification?.body ?? (data['body']?.toString() ?? '');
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

      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        unawaited(handleNotificationTapPayload(message.data));
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        Future.delayed(const Duration(milliseconds: 500), () {
          unawaited(handleNotificationTapPayload(initialMsg.data));
        });
      }

      AuthController.instance.addListener(_onAuthChanged);
      if (AuthController.instance.isAuthenticated) {
        unawaited(syncFcmToken());
      }

      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        _currentFcmToken = newToken;
        if (AuthController.instance.isAuthenticated) {
          unawaited(_registerTokenWithBackend(newToken));
        }
      });
    } catch (e) {
      debugPrint('[PushNotificationService] Init skipped/error: $e');
    }
  }

  void _onAuthChanged() {
    final auth = AuthController.instance;
    if (auth.isAuthenticated &&
        auth.currentUserId != null &&
        auth.currentUserId != _lastSyncedUserId) {
      _lastSyncedUserId = auth.currentUserId;
      unawaited(syncFcmToken());
    } else if (!auth.isAuthenticated) {
      _lastSyncedUserId = null;
    }
  }

  Future<void> syncFcmToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        _currentFcmToken = token;
        await _registerTokenWithBackend(token);
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Token sync warning: $e');
    }
  }

  Future<bool> _registerTokenWithBackend(String fcmToken) async {
    if (!AuthController.instance.isAuthenticated) return false;
    try {
      return await _apiService.registerFcmToken(
        fcmToken: fcmToken,
        platform: _currentPlatform,
      );
    } catch (e) {
      debugPrint('[PushNotificationService] register-token error: $e');
      return false;
    }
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

      final String channelId;
      final String channelName;
      final String channelDesc;
      final String subText;
      if (type == NotificationTypes.chatMessage ||
          type == NotificationTypes.communityChat) {
        channelId = chatChannelId;
        channelName = 'Messages & Group Chats';
        channelDesc = 'Direct messages, activity chats, and community updates.';
        subText = 'TOLII · Chat';
      } else if (type.toLowerCase().contains('booking')) {
        channelId = bookingChannelId;
        channelName = 'Bookings & Offers';
        channelDesc = 'Confirmed venue bookings, reminders, and TOLII offers.';
        subText = 'TOLII · Booking';
      } else if (type.toLowerCase().contains('activity') ||
          type.toLowerCase().contains('join')) {
        channelId = activityChannelId;
        channelName = 'Activities & Invitations';
        channelDesc = 'Invitations, join requests, and schedule updates.';
        subText = 'TOLII · Activity';
      } else {
        channelId = androidChannelId;
        channelName = androidChannelName;
        channelDesc = androidChannelDescription;
        subText = 'TOLII';
      }

      final int notifIntId = effectiveKey.hashCode & 0x7fffffff;
      final androidDetails = AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        icon: 'ic_stat_tolii',
        subText: subText,
        importance: Importance.max,
        priority: Priority.high,
        color: const Color(0xFF063E9E),
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: subText,
        ),
        groupKey: roomId.isNotEmpty ? 'tolii_room_$roomId' : 'tolii_$channelId',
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
      debugPrint('[PushNotificationService] showLocalNotification error (retrying fallback icon): $e');
      try {
        final fallbackId = effectiveKeyFallback(uniqueKey, data);
        await _localNotifications.show(
          fallbackId,
          title,
          body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              androidChannelId,
              androidChannelName,
              channelDescription: androidChannelDescription,
              icon: '@mipmap/ic_launcher',
              importance: Importance.max,
              priority: Priority.high,
              color: const Color(0xFF063E9E),
              styleInformation: BigTextStyleInformation(body),
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
          payload: jsonEncode(data),
        );
      } catch (e2) {
        debugPrint('[PushNotificationService] fallback notification error: $e2');
      }
    }
  }

  int effectiveKeyFallback(String uniqueKey, Map<String, dynamic> data) {
    final id = data['notificationId']?.toString().trim() ?? '';
    return (id.isNotEmpty ? id : uniqueKey).hashCode & 0x7fffffff;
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
    AuthController.instance.removeListener(_onAuthChanged);
    _tokenRefreshSub?.cancel();
  }
}
