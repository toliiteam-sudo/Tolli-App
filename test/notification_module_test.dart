import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tolii/constants/app_assets.dart';
import 'package:tolii/controllers/activities_controller.dart';
import 'package:tolii/controllers/notification_controller.dart';
import 'package:tolii/models/activity_model.dart';
import 'package:tolii/models/notification_model.dart';
import 'package:tolii/modules/chat/models/chat_module_models.dart';
import 'package:tolii/modules/chat/widgets/chat_tab_slider.dart';
import 'package:tolii/views/activity_detail_screen.dart';
import 'package:tolii/views/community_chat_screen.dart';
import 'package:tolii/views/notifications_screen.dart';
import 'package:tolii/widgets/custom_bottom_nav_bar.dart';
import 'package:tolii/widgets/toli_header.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    final ctrl = NotificationController.instance;
    ctrl.leaveChatRoom(ctrl.activeChatRoomId ?? '');
    ctrl.setTestRetryHandler(null);
    ctrl.setTestNotifications(const []);
  });

  group('1. NotificationModel Serialization', () {
    test('parses all activity and chat types with null/missing fields safely', () {
      const types = [
        NotificationTypes.joinRequest,
        NotificationTypes.requestAccepted,
        NotificationTypes.requestRejected,
        NotificationTypes.activityUpdated,
        NotificationTypes.activityCancelled,
        NotificationTypes.chatMessage,
        NotificationTypes.communityChat,
      ];

      for (final type in types) {
        final parsed = NotificationModel.fromMap(
          {
            'recipientId': 'u_recv',
            'type': type,
            'title': 'Title $type',
            'body': 'Body $type',
            'createdAt': '2026-12-07T10:00:00.000Z',
            'isRead': type == NotificationTypes.requestAccepted,
            'relatedActivityId': type == NotificationTypes.communityChat ? null : 'act_1',
            'relatedCommunityId': type == NotificationTypes.communityChat ? 'comm_1' : null,
            'relatedChatRoomId': type == NotificationTypes.chatMessage
                ? 'act_1'
                : (type == NotificationTypes.communityChat ? 'comm_1' : null),
            'isActivityGroup': type == NotificationTypes.chatMessage,
            'eventKey': 'evt_$type',
            'messageCount': 3,
          },
          id: 'doc_$type',
        );

        expect(parsed.id, equals('doc_$type'));
        expect(parsed.recipientId, equals('u_recv'));
        expect(parsed.type, equals(type));
        expect(parsed.createdAt, isNotNull);
        expect(parsed.eventKey, equals('evt_$type'));
        expect(parsed.messageCount, equals(3));
        expect(
          parsed.isChatNotification,
          equals(type == NotificationTypes.chatMessage || type == NotificationTypes.communityChat),
        );
      }

      // Missing / null fields fallback safely
      final sparse = NotificationModel.fromMap({}, id: 'sparse_1');
      expect(sparse.id, equals('sparse_1'));
      expect(sparse.recipientId, equals(''));
      expect(sparse.type, equals(NotificationTypes.general));
      expect(sparse.title, equals(''));
      expect(sparse.body, equals(''));
      expect(sparse.isRead, isFalse);
      expect(sparse.isActivityGroup, isFalse);
      expect(sparse.messageCount, equals(1));
      expect(sparse.createdAt, isNull);
    });
  });

  group('2. Ordering, Unread Counts, Mark Read & Deduplication', () {
    test('NotificationController sorts newest first and computes unread & room chat counts', () {
      final ctrl = NotificationController.instance;
      final now = DateTime.now();

      ctrl.setTestNotifications([
        NotificationModel(
          id: 'old',
          recipientId: 'u1',
          type: NotificationTypes.activityUpdated,
          title: 'Older update',
          body: 'Venue updated',
          createdAt: now.subtract(const Duration(hours: 2)),
          isRead: false,
          relatedActivityId: 'act_1',
        ),
        NotificationModel(
          id: 'newest_chat',
          recipientId: 'u1',
          type: NotificationTypes.chatMessage,
          title: 'Cricket Chat (3 new messages)',
          body: 'Raj: See you at 6!',
          createdAt: now,
          isRead: false,
          relatedActivityId: 'act_1',
          relatedChatRoomId: 'act_1',
          isActivityGroup: true,
          messageCount: 3,
        ),
        NotificationModel(
          id: 'mid_comm',
          recipientId: 'u1',
          type: NotificationTypes.communityChat,
          title: 'Cycling Crew',
          body: 'Meet: Morning ride?',
          createdAt: now.subtract(const Duration(minutes: 15)),
          isRead: false,
          relatedCommunityId: 'disc_2',
          relatedChatRoomId: 'disc_2',
          isActivityGroup: false,
          messageCount: 2,
        ),
        NotificationModel(
          id: 'already_read',
          recipientId: 'u1',
          type: NotificationTypes.requestAccepted,
          title: 'Accepted',
          body: 'Done',
          createdAt: now.subtract(const Duration(minutes: 30)),
          isRead: true,
        ),
      ]);

      expect(ctrl.notifications.map((n) => n.id).toList(), [
        'newest_chat',
        'mid_comm',
        'already_read',
        'old',
      ]);
      expect(ctrl.unreadCount, equals(3));
      expect(ctrl.unreadChatCountForRoom('act_1', isActivityGroup: true), equals(3));
      expect(ctrl.unreadChatCountForRoom('disc_2', isActivityGroup: false), equals(2));
      expect(ctrl.totalUnreadActivityChatCount, equals(3));
      expect(ctrl.totalUnreadCommunityChatCount, equals(2));
      expect(ctrl.totalUnreadChatCount, equals(5));
    });

    test('markAsRead, markRoomNotificationsAsRead, and markAllAsRead reduce badge counts', () async {
      final ctrl = NotificationController.instance;
      ctrl.setTestNotifications([
        NotificationModel(
          id: 'n1',
          recipientId: 'u1',
          type: NotificationTypes.activityUpdated,
          title: 'Time changed',
          body: '7:00 PM',
          createdAt: DateTime.now(),
          isRead: false,
        ),
        NotificationModel(
          id: 'n2',
          recipientId: 'u1',
          type: NotificationTypes.chatMessage,
          title: 'Game Chat',
          body: 'Hi',
          createdAt: DateTime.now(),
          isRead: false,
          relatedChatRoomId: 'room_1',
          isActivityGroup: true,
          messageCount: 2,
        ),
        NotificationModel(
          id: 'n3',
          recipientId: 'u1',
          type: NotificationTypes.activityCancelled,
          title: 'Cancelled',
          body: 'Rain',
          createdAt: DateTime.now(),
          isRead: false,
        ),
      ]);

      expect(ctrl.unreadCount, equals(3));

      await ctrl.markAsRead('n1');
      expect(ctrl.unreadCount, equals(2));
      expect(ctrl.notifications.firstWhere((n) => n.id == 'n1').isRead, isTrue);

      await ctrl.markRoomNotificationsAsRead('room_1', isActivityGroup: true);
      expect(ctrl.unreadCount, equals(1));
      expect(ctrl.totalUnreadChatCount, equals(0));

      await ctrl.markAllAsRead();
      expect(ctrl.unreadCount, equals(0));
      expect(ctrl.hasUnread, isFalse);
    });

    test('deduplication guard collapses duplicate eventKeys and active-room suppresses unread alerts', () {
      final ctrl = NotificationController.instance;
      final now = DateTime.now();

      ctrl.enterChatRoom('room_open', isActivityGroup: true);
      ctrl.setTestNotifications([
        NotificationModel(
          id: 'dup_a',
          recipientId: 'u1',
          type: NotificationTypes.activityUpdated,
          title: 'Update',
          body: 'First copy',
          createdAt: now,
          isRead: false,
          eventKey: 'upd_act1_v1',
        ),
        NotificationModel(
          id: 'dup_b',
          recipientId: 'u1',
          type: NotificationTypes.activityUpdated,
          title: 'Update',
          body: 'Duplicate copy',
          createdAt: now.subtract(const Duration(seconds: 1)),
          isRead: false,
          eventKey: 'upd_act1_v1',
        ),
        NotificationModel(
          id: 'open_room_chat',
          recipientId: 'u1',
          type: NotificationTypes.chatMessage,
          title: 'Open Room',
          body: 'Should auto-mark read',
          createdAt: now,
          isRead: false,
          relatedChatRoomId: 'room_open',
          isActivityGroup: true,
        ),
      ]);

      // Only 1 copy of upd_act1_v1 survives, and open_room_chat is auto-marked read
      expect(ctrl.notifications.length, equals(2));
      expect(ctrl.unreadCount, equals(1));
      expect(ctrl.unreadChatCountForRoom('room_open', isActivityGroup: true), equals(0));
    });
  });

  group('3. NotificationsScreen UI States, Inline Actions & Deep Navigation', () {
    testWidgets('renders Loading, Empty, and Error + Retry states', (WidgetTester tester) async {
      final ctrl = NotificationController.instance;
      var retried = false;
      ctrl.setTestRetryHandler(() {
        retried = true;
        ctrl.setTestNotifications(const []);
      });

      // Loading state
      ctrl.setTestLoading(true);
      await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading notifications...'), findsOneWidget);

      // Error + Retry state
      ctrl.setTestError('Network error loading notifications.');
      await tester.pump();
      expect(find.text('Network error loading notifications.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retried, isTrue);

      // Empty state
      expect(find.text('No notifications yet'), findsOneWidget);
    });

    testWidgets('displays unread styling, type icons, and Mark All Read action',
        (WidgetTester tester) async {
      final ctrl = NotificationController.instance;
      ctrl.setTestNotifications([
        NotificationModel(
          id: 'chat_1',
          recipientId: 'u1',
          type: NotificationTypes.chatMessage,
          title: 'Box Cricket Chat',
          body: 'Aarav: Bringing balls',
          createdAt: DateTime.now(),
          isRead: false,
          relatedActivityId: 'act_1',
          relatedChatRoomId: 'act_1',
          isActivityGroup: true,
        ),
        NotificationModel(
          id: 'comm_1',
          recipientId: 'u1',
          type: NotificationTypes.communityChat,
          title: 'Cycling Crew',
          body: 'Kuldip: 6 AM start',
          createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
          isRead: false,
          relatedCommunityId: 'disc_2',
          relatedChatRoomId: 'disc_2',
          isActivityGroup: false,
        ),
        NotificationModel(
          id: 'cancel_1',
          recipientId: 'u1',
          type: NotificationTypes.activityCancelled,
          title: 'Activity Cancelled',
          body: 'Rainy turf cancelled',
          createdAt: DateTime.now().subtract(const Duration(hours: 1)),
          isRead: true,
          relatedActivityId: 'act_2',
        ),
      ]);

      await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
      await tester.pump();

      expect(find.byIcon(Icons.forum_rounded), findsOneWidget);
      expect(find.byIcon(Icons.groups_rounded), findsOneWidget);
      expect(find.byIcon(Icons.event_busy_rounded), findsOneWidget);
      expect(find.byKey(const ValueKey('unread_dot_chat_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('unread_dot_comm_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('unread_dot_cancel_1')), findsNothing);
      expect(find.text('Read all'), findsOneWidget);

      await tester.tap(find.text('Read all'));
      await tester.pump();
      expect(ctrl.unreadCount, equals(0));
      expect(find.text('Read all'), findsNothing);
    });

    testWidgets('inline Approve prevents double-tap during async work and handles failure gracefully',
        (WidgetTester tester) async {
      final ctrl = NotificationController.instance;
      final completer = Completer<bool>();
      int callCount = 0;

      ctrl.setTestNotifications([
        NotificationModel(
          id: 'req_1',
          recipientId: 'host_1',
          type: NotificationTypes.joinRequest,
          title: 'New join request',
          body: 'Vatsal requested to join Pickleball',
          createdAt: DateTime.now(),
          isRead: false,
          relatedActivityId: 'act_pk',
          senderId: 'u_vatsal',
          senderName: 'Vatsal',
          requestStatus: 'PENDING',
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            onRespondJoinRequest: (item, accept) {
              callCount++;
              return completer.future;
            },
          ),
        ),
      );
      await tester.pump();

      // Double tap Approve while first request is still in-flight
      await tester.tap(find.text('Approve'));
      await tester.pump();
      await tester.tap(find.text('Approve'));
      await tester.pump();

      expect(callCount, equals(1));

      // Simulate failure (e.g., activity full) -> card stays safely without crashing
      completer.complete(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('Unable to approve Vatsal'), findsOneWidget);
      expect(ctrl.notifications.length, equals(1));

      // Now test successful Decline
      int declineCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            onRespondJoinRequest: (item, accept) async {
              declineCalls++;
              expect(accept, isFalse);
              return true;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Decline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(declineCalls, equals(1));
      expect(ctrl.notifications, isEmpty);
    });

    testWidgets('tapping activity notification navigates to ActivityDetailScreen',
        (WidgetTester tester) async {
      final ctrl = NotificationController.instance;
      final activitiesCtrl = ActivitiesController();
      activitiesCtrl.reset();
      final act = ActivityModel(
        id: 'act_nav_1',
        title: 'Evening Pickleball',
        subtitle: 'Today · 7:00 PM · Sidsar',
        iconAsset: AppAssets.actPickleball,
        skillLevel: SkillLevel.allLevels,
        joinedPlayers: 2,
        totalPlayers: 6,
        pricePerPerson: 120,
        hostId: 'host_1',
        date: DateTime.now().add(const Duration(hours: 3)),
      );
      activitiesCtrl.addActivity(act);

      ctrl.setTestNotifications([
        NotificationModel(
          id: 'upd_nav',
          recipientId: 'u1',
          type: NotificationTypes.activityUpdated,
          title: 'Evening Pickleball updated',
          body: 'Host updated date & time.',
          createdAt: DateTime.now(),
          isRead: false,
          relatedActivityId: 'act_nav_1',
        ),
      ]);

      await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
      await tester.pump();

      await tester.tap(find.text('Evening Pickleball updated'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(ActivityDetailScreen), findsOneWidget);
      expect(ctrl.unreadCount, equals(0));
    });

    testWidgets('tapping chat notification navigates to CommunityChatScreen with matching room and flag',
        (WidgetTester tester) async {
      final ctrl = NotificationController.instance;
      ctrl.setTestNotifications([
        NotificationModel(
          id: 'chat_nav',
          recipientId: 'u1',
          type: NotificationTypes.communityChat,
          title: 'Cycling Crew',
          body: 'Kuldip: Ride at 6 AM!',
          createdAt: DateTime.now(),
          isRead: false,
          relatedCommunityId: 'disc_2',
          relatedChatRoomId: 'disc_2',
          chatRoomTitle: 'Cycling Crew',
          isActivityGroup: false,
        ),
      ]);

      await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
      await tester.pump();

      await tester.tap(find.text('Cycling Crew'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final chatFinder = find.byType(CommunityChatScreen);
      expect(chatFinder, findsOneWidget);
      final chatScreen = tester.widget<CommunityChatScreen>(chatFinder);
      expect(chatScreen.communityId, equals('disc_2'));
      expect(chatScreen.isActivityGroup, isFalse);
      expect(ctrl.unreadCount, equals(0));
    });
  });

  group('4. Unread Badges Sync (Bell, Slider & Bottom Nav)', () {
    testWidgets('ToliHeader, ChatTabSlider, and CustomBottomNavBar render live unread badges',
        (WidgetTester tester) async {
      final ctrl = NotificationController.instance;
      ctrl.setTestNotifications([
        NotificationModel(
          id: 'b1',
          recipientId: 'u1',
          type: NotificationTypes.chatMessage,
          title: 'Cricket Chat',
          body: 'Yo',
          createdAt: DateTime.now(),
          isRead: false,
          relatedActivityId: 'act_b1',
          relatedChatRoomId: 'act_b1',
          isActivityGroup: true,
          messageCount: 4,
        ),
        NotificationModel(
          id: 'b2',
          recipientId: 'u1',
          type: NotificationTypes.communityChat,
          title: 'Cycling Crew',
          body: 'Let us ride',
          createdAt: DateTime.now(),
          isRead: false,
          relatedCommunityId: 'disc_2',
          relatedChatRoomId: 'disc_2',
          isActivityGroup: false,
          messageCount: 2,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const ToliHeader(title: 'Hey Player!', subtitle: 'Bhavnagar'),
                ChatTabSlider(
                  selectedTab: ChatFilterTab.activities,
                  activityCount: 1,
                  communityCount: 1,
                  activityUnreadCount: ctrl.totalUnreadActivityChatCount,
                  communityUnreadCount: ctrl.totalUnreadCommunityChatCount,
                  onTabChanged: (_) {},
                ),
              ],
            ),
            bottomNavigationBar: CustomBottomNavBar(
              currentIndex: 0,
              onTap: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      // ToliHeader shows 2 unread notifications; ChatTabSlider shows 4 & 2; BottomNav shows 6
      expect(find.text('2'), findsNWidgets(2)); // bell badge (2 notifications) + community unread (2)
      expect(find.text('4'), findsOneWidget); // activity chat unread (4)
      expect(find.text('6'), findsOneWidget); // bottom nav total unread chats (4+2=6)
    });
  });

  group('5. Clear All, Swipe Dismiss & Filter Pills', () {
    testWidgets('NotificationsScreen filters by Unread/Chats and clears all notifications',
        (WidgetTester tester) async {
      final ctrl = NotificationController.instance;
      ctrl.setTestNotifications([
        NotificationModel(
          id: 'f1',
          recipientId: 'u1',
          type: NotificationTypes.chatMessage,
          title: 'Cricket Chat',
          body: 'See you at 7!',
          createdAt: DateTime.now(),
          isRead: false,
          relatedActivityId: 'act_f1',
          relatedChatRoomId: 'act_f1',
          isActivityGroup: true,
        ),
        NotificationModel(
          id: 'f2',
          recipientId: 'u1',
          type: NotificationTypes.activityUpdated,
          title: 'Badminton Updated',
          body: 'Venue changed',
          createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
          isRead: true,
          relatedActivityId: 'act_f2',
        ),
      ]);

      await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
      await tester.pump();

      expect(find.text('Cricket Chat'), findsOneWidget);
      expect(find.text('Badminton Updated'), findsOneWidget);
      expect(find.text('Clear all'), findsOneWidget);

      // Filter to Chats only
      await tester.tap(find.text('Chats'));
      await tester.pump();
      expect(find.text('Cricket Chat'), findsOneWidget);
      expect(find.text('Badminton Updated'), findsNothing);

      // Back to All
      await tester.tap(find.text('All'));
      await tester.pump();
      expect(find.text('Badminton Updated'), findsOneWidget);

      // Clear all via confirmation dialog
      await tester.tap(find.text('Clear all'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Clear All Notifications?'), findsOneWidget);

      await tester.tap(find.text('Clear All'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(ctrl.notifications, isEmpty);
      expect(ctrl.unreadCount, equals(0));
      expect(find.text('No notifications yet'), findsOneWidget);
    });
  });
}
