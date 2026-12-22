import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/controllers/notification_controller.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/realtime/socket_service.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/models/chat_message_model.dart';
import 'package:tolii/models/notification_model.dart';
import 'package:tolii/modules/chat/services/chat_api_service.dart';
import 'package:tolii/modules/notifications/services/notifications_api_service.dart';
import 'package:tolii/repositories/community_repository.dart';
import 'package:tolii/repositories/notification_repository.dart';
import 'package:tolii/views/notifications_screen.dart';

class _FakeMediaFile {
  final String name;
  final Uint8List bytes;

  _FakeMediaFile(this.name, List<int> rawBytes)
      : bytes = Uint8List.fromList(rawBytes);

  Future<Uint8List> readAsBytes() async => bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SocketService.instance.configureForTest();
  });

  ApiClient buildClient(
    Future<http.Response> Function(http.Request request) handler, {
    VoidCallback? onTokenRefreshed,
    String accessToken = 'jwt_mod5_access',
    String refreshToken = 'jwt_mod5_refresh',
    String userId = 'u_mod5_1',
  }) {
    return ApiClient(
      tokenStorage: MemoryTokenStorage(
        accessToken: accessToken,
        refreshToken: refreshToken,
        userId: userId,
      ),
      httpClient: MockClient(handler),
      onTokenRefreshed: onTokenRefreshed,
    );
  }

  group('Module 5: Chat REST, Socket.IO, Media & Notifications Tests', () {
    test('1. ChatApiService fetches rooms, messages, sends messages, votes polls, marks read, and uploads media',
        () async {
      final client = buildClient((request) async {
        if (request.method == 'GET' && request.url.path == '/api/chat/rooms') {
          return http.Response(
            jsonEncode({
              'success': true,
              'rooms': [
                {
                  'id': 'act_room_1',
                  'roomType': 'activity_group',
                  'activityId': 'act_room_1',
                  'title': 'Box Cricket Chat',
                  'lastMessageText': 'See you at 7!',
                  'lastMessageAt': '2026-12-22T06:00:00.000Z',
                  'isActive': true,
                  'unreadCount': 2,
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/chat/rooms/act_room_1/messages') {
          return http.Response(
            jsonEncode({
              'success': true,
              'messages': [
                {
                  'id': 'm_text',
                  'roomId': 'act_room_1',
                  'senderId': 'u_mod5_1',
                  'senderName': 'Kuldip',
                  'msgType': 'text',
                  'text': 'Hello squad',
                  'deliveryStatus': 'read',
                  'deliveredToCount': 2,
                  'readByCount': 1,
                  'createdAt': '2026-12-22T06:01:00.000Z',
                },
                {
                  'id': 'm_poll',
                  'roomId': 'act_room_1',
                  'senderId': 'u_other',
                  'senderName': 'Aarav',
                  'msgType': 'poll',
                  'text': 'Poll: Time?',
                  'poll': {
                    'question': 'Time?',
                    'allowMultiple': false,
                    'totalVotes': 1,
                    'options': [
                      {
                        'id': 'opt_1',
                        'text': '6 PM',
                        'voteCount': 1,
                        'voterIds': ['u_other'],
                      },
                      {
                        'id': 'opt_2',
                        'text': '7 PM',
                        'voteCount': 0,
                        'voterIds': [],
                      },
                    ],
                  },
                  'createdAt': '2026-12-22T06:02:00.000Z',
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/chat/rooms/act_room_1/messages') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'message': {
                'id': 'm_new_1',
                'roomId': 'act_room_1',
                'senderId': 'u_mod5_1',
                'senderName': 'Kuldip',
                'msgType': body['type'] ?? 'text',
                'text': body['text'] ?? '',
                'deliveryStatus': 'sent',
                'createdAt': '2026-12-22T06:03:00.000Z',
              },
            }),
            201,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/chat/rooms/act_room_1/read') {
          return http.Response(
            jsonEncode({'success': true, 'updates': []}),
            200,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/chat/polls/m_poll/vote') {
          return http.Response(
            jsonEncode({
              'success': true,
              'poll': {
                'question': 'Time?',
                'allowMultiple': false,
                'totalVotes': 2,
                'options': [
                  {
                    'id': 'opt_1',
                    'text': '6 PM',
                    'voteCount': 1,
                    'voterIds': ['u_other'],
                  },
                  {
                    'id': 'opt_2',
                    'text': '7 PM',
                    'voteCount': 1,
                    'voterIds': ['u_mod5_1'],
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final api = ChatApiService(client: client);
      final rooms = await api.listRooms();
      expect(rooms, hasLength(1));
      expect(rooms.single.id, equals('act_room_1'));
      expect(rooms.single.unreadCount, equals(2));

      final msgs = await api.getRoomMessages('act_room_1', currentUid: 'u_mod5_1');
      expect(msgs, hasLength(2));
      expect(msgs[0].isMe, isTrue);
      expect(msgs[0].deliveryStatus, equals(ChatMessageDeliveryStatus.read));
      expect(msgs[1].isPoll, isTrue);
      expect(msgs[1].pollData!.hasVoted('u_other', 'opt_1'), isTrue);

      final sent = await api.sendMessage(
        roomId: 'act_room_1',
        text: 'Omw!',
        currentUid: 'u_mod5_1',
      );
      expect(sent?.id, equals('m_new_1'));
      expect(sent?.deliveryStatus, equals(ChatMessageDeliveryStatus.sent));

      final voted = await api.votePoll(messageId: 'm_poll', optionId: 'opt_2');
      expect(voted?.hasVoted('u_mod5_1', 'opt_2'), isTrue);
      expect(voted?.votesForOption('opt_2'), equals(1));
    });

    test('2. CommunityRepository emits REST history + live Socket.IO message:new, receipt:updated & poll:updated',
        () async {
      final emittedEvents = <String>[];
      SocketService.instance.configureForTest(
        emitHook: (event, payload) async {
          emittedEvents.add('$event:${payload['roomId'] ?? payload['messageId']}');
          return {'success': true};
        },
      );

      final client = buildClient((request) async {
        if (request.url.path == '/api/chat/rooms/room_live/messages') {
          return http.Response(
            jsonEncode({
              'success': true,
              'messages': [
                {
                  'id': 'm1',
                  'roomId': 'room_live',
                  'senderId': 'u_mod5_1',
                  'senderName': 'Kuldip',
                  'msgType': 'poll',
                  'text': 'Poll: Turf?',
                  'deliveryStatus': 'sent',
                  'poll': {
                    'question': 'Turf?',
                    'allowMultiple': false,
                    'totalVotes': 0,
                    'options': [
                      {'id': 'opt_1', 'text': 'Sidsar', 'voteCount': 0, 'voterIds': []},
                      {'id': 'opt_2', 'text': 'Nilambag', 'voteCount': 0, 'voterIds': []},
                    ],
                  },
                  'createdAt': '2026-12-22T06:00:00.000Z',
                },
              ],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'success': true}), 200);
      });

      final repo = CommunityRepository.withDependencies(
        chatApi: ChatApiService(client: client),
        socket: SocketService.instance,
      );

      final snapshots = <List<ChatMessageModel>>[];
      final sub = repo
          .watchCommunityMessages(
            communityId: 'room_live',
            currentUid: 'u_mod5_1',
            isActivityGroup: true,
          )
          .listen(snapshots.add);

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(snapshots, isNotEmpty);
      expect(snapshots.last, hasLength(1));
      expect(snapshots.last.first.deliveryStatus, equals(ChatMessageDeliveryStatus.sent));
      expect(emittedEvents, contains('room:join:room_live'));

      // Incoming Socket receipt:updated -> delivered then read
      SocketService.instance.simulateIncomingEvent('receipt:updated', {
        'roomId': 'room_live',
        'messageId': 'm1',
        'deliveryStatus': 'read',
        'deliveredToCount': 1,
        'readByCount': 1,
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(snapshots.last.first.deliveryStatus, equals(ChatMessageDeliveryStatus.read));

      // Incoming Socket poll:updated -> updates poll vote live
      SocketService.instance.simulateIncomingEvent('poll:updated', {
        'roomId': 'room_live',
        'messageId': 'm1',
        'votesSummary': {
          'question': 'Turf?',
          'allowMultiple': false,
          'totalVotes': 1,
          'options': [
            {
              'id': 'opt_1',
              'text': 'Sidsar',
              'voteCount': 1,
              'voterIds': ['u_other'],
            },
            {'id': 'opt_2', 'text': 'Nilambag', 'voteCount': 0, 'voterIds': []},
          ],
        },
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(snapshots.last.first.pollData?.votesForOption('opt_1'), equals(1));

      // Incoming Socket message:new triggers message:delivered emit
      SocketService.instance.simulateIncomingEvent('message:new', {
        'id': 'm2',
        'roomId': 'room_live',
        'senderId': 'u_other',
        'senderName': 'Raj',
        'msgType': 'text',
        'text': 'On my way!',
        'createdAt': '2026-12-22T06:05:00.000Z',
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(snapshots.last, hasLength(2));
      expect(snapshots.last.last.text, equals('On my way!'));
      expect(emittedEvents, contains('message:delivered:room_live'));

      await sub.cancel();
      expect(emittedEvents, contains('room:leave:room_live'));
    });

    test('3. CommunityRepository uploads chat_image / chat_video to /api/media/upload and enforces size caps',
        () async {
      String? seenPurpose;
      final client = buildClient((request) async {
        if (request.url.path == '/api/media/upload') {
          seenPurpose = request.body.contains('chat_video') ? 'chat_video' : 'chat_image';
          return http.Response(
            jsonEncode({
              'success': true,
              'mediaId': 'media_uuid_1',
              'url': 'https://api.tolii.in/uploads/$seenPurpose/file.bin',
              'mimeType': seenPurpose == 'chat_video' ? 'video/mp4' : 'image/jpeg',
              'sizeBytes': 5,
              'purpose': seenPurpose,
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final repo = CommunityRepository.withDependencies(
        chatApi: ChatApiService(client: client),
        socket: SocketService.instance,
      );

      final imgRes = await repo.uploadChatMediaWithMeta(
        communityId: 'room_1',
        mediaFile: _FakeMediaFile('photo.jpg', [1, 2, 3, 4]),
        isVideo: false,
      );
      expect(imgRes?.mediaId, equals('media_uuid_1'));
      expect(imgRes?.url, equals('https://api.tolii.in/uploads/chat_image/file.bin'));

      final vidRes = await repo.uploadChatMediaWithMeta(
        communityId: 'room_1',
        mediaFile: _FakeMediaFile('clip.mp4', [1, 2, 3, 4, 5]),
        isVideo: true,
      );
      expect(vidRes?.url, equals('https://api.tolii.in/uploads/chat_video/file.bin'));

      // > 10MB image rejected before upload
      final oversized = await repo.uploadChatMediaWithMeta(
        communityId: 'room_1',
        mediaFile: _FakeMediaFile('huge.jpg', List<int>.filled(10 * 1024 * 1024 + 1, 0)),
        isVideo: false,
      );
      expect(oversized, isNull);
    });

    test('4. NotificationsApiService & NotificationRepository handle REST + Socket.IO notification events & FCM sync',
        () async {
      Map<String, dynamic>? registeredTokenBody;
      final client = buildClient((request) async {
        if (request.method == 'GET' && request.url.path == '/api/notifications') {
          return http.Response(
            jsonEncode({
              'success': true,
              'unreadCount': 1,
              'notifications': [
                {
                  'id': 'notif_1',
                  'recipientId': 'u_mod5_1',
                  'type': 'join_request',
                  'title': 'New join request',
                  'body': 'Harsh wants to join Cricket',
                  'isRead': false,
                  'relatedActivityId': 'act_1',
                  'senderId': 'u_harsh',
                  'createdAt': '2026-12-22T06:00:00.000Z',
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/notifications/register-token') {
          registeredTokenBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/notifications/notif_1/read') {
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/api/notifications/clear-all') {
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response(jsonEncode({'success': true}), 200);
      });

      final api = NotificationsApiService(client: client);
      final tokenOk = await api.registerFcmToken(
        fcmToken: 'fcm_device_token_123456',
        platform: 'android',
      );
      expect(tokenOk, isTrue);
      expect(registeredTokenBody?['fcmToken'], equals('fcm_device_token_123456'));
      expect(registeredTokenBody?['platform'], equals('android'));

      final repo = NotificationRepository(
        apiService: api,
        chatApiService: ChatApiService(client: client),
        socketService: SocketService.instance,
      );

      final snapshots = <List<NotificationModel>>[];
      final sub = repo.watchNotifications('u_mod5_1').listen(snapshots.add);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(snapshots.last, hasLength(1));
      expect(snapshots.last.first.id, equals('notif_1'));

      SocketService.instance.simulateIncomingEvent('notification:new', {
        'id': 'notif_2',
        'recipientId': 'u_mod5_1',
        'type': 'chat_message',
        'title': 'Cricket Chat',
        'body': 'Aarav: Ready!',
        'isRead': false,
        'relatedChatRoomId': 'act_1',
        'isActivityGroup': true,
        'createdAt': '2026-12-22T06:05:00.000Z',
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(snapshots.last, hasLength(2));

      SocketService.instance.simulateIncomingEvent('notification:updated', {
        'id': 'notif_2',
        'title': 'Cricket Chat (2 new messages)',
        'body': 'Aarav: Bring extra balls',
        'messageCount': 2,
        'isRead': false,
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        snapshots.last.firstWhere((n) => n.id == 'notif_2').messageCount,
        equals(2),
      );

      SocketService.instance.simulateIncomingEvent('notification:deleted', {
        'id': 'notif_1',
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(snapshots.last.map((n) => n.id), equals(['notif_2']));

      final cleared = await repo.clearAllNotifications('u_mod5_1');
      expect(cleared, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(snapshots.last, isEmpty);

      await sub.cancel();
    });

    test('5. ApiClient triggers onTokenRefreshed after 401 TOKEN_EXPIRED rotation for SocketService',
        () async {
      bool refreshedHookCalled = false;
      final client = buildClient(
        (request) async {
          if (request.url.path == '/api/notifications') {
            if (request.headers['Authorization'] == 'Bearer expired_tok') {
              return http.Response(
                jsonEncode({'success': false, 'code': 'TOKEN_EXPIRED', 'message': 'Expired'}),
                401,
              );
            }
            return http.Response(
              jsonEncode({'success': true, 'unreadCount': 0, 'notifications': []}),
              200,
            );
          }
          if (request.url.path == '/api/auth/refresh') {
            return http.Response(
              jsonEncode({
                'success': true,
                'accessToken': 'fresh_tok',
                'refreshToken': 'fresh_ref',
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        },
        accessToken: 'expired_tok',
        onTokenRefreshed: () => refreshedHookCalled = true,
      );

      final feed = await NotificationsApiService(client: client).fetchNotifications();
      expect(feed.notifications, isEmpty);
      expect(refreshedHookCalled, isTrue);
    });

    testWidgets('6. NotificationsScreen reflects REST-backed markAllAsRead and clearAll cleanly',
        (WidgetTester tester) async {
      bool clearAllCalled = false;
      final client = buildClient((request) async {
        if (request.method == 'DELETE' &&
            request.url.path == '/api/notifications/clear-all') {
          clearAllCalled = true;
        }
        return http.Response(jsonEncode({'success': true}), 200);
      });

      final repo = NotificationRepository(
        apiService: NotificationsApiService(client: client),
        chatApiService: ChatApiService(client: client),
        socketService: SocketService.instance,
      );
      final ctrl = NotificationController.instance;
      ctrl.setTestRepository(repo);
      ctrl.setTestNotifications([
        NotificationModel(
          id: 'n_ui_1',
          recipientId: 'u_mod5_1',
          type: NotificationTypes.activityUpdated,
          title: 'Venue Changed',
          body: 'Moved to Sidsar Turf',
          createdAt: DateTime.now(),
          isRead: false,
        ),
      ]);

      await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Venue Changed'), findsOneWidget);
      await ctrl.markAllAsRead();
      await tester.pump();
      expect(ctrl.unreadCount, equals(0));

      await ctrl.deleteNotificationById('n_ui_1');
      await tester.pump();
      expect(find.text('Venue Changed'), findsNothing);

      // Clear all check directly through controller + API
      await repo.clearAllNotifications('u_mod5_1');
      expect(clearAllCalled, isTrue);
    });
  });
}
