import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tolii/constants/app_assets.dart';
import 'package:tolii/models/activity_model.dart';
import 'package:tolii/modules/chat/models/chat_module_models.dart';
import 'package:tolii/modules/chat/presenters/chat_hub_presenter.dart';
import 'package:tolii/modules/chat/views/activity_group_detail_screen.dart';
import 'package:tolii/modules/chat/widgets/chat_attachment_sheet.dart';
import 'package:tolii/modules/chat/widgets/chat_location_bubble.dart';
import 'package:tolii/modules/chat/widgets/chat_media_bubble.dart';
import 'package:tolii/modules/chat/widgets/chat_message_ticks.dart';
import 'package:tolii/modules/chat/widgets/chat_poll_bubble.dart';
import 'package:tolii/modules/chat/widgets/chat_reply_preview.dart';
import 'package:tolii/modules/chat/widgets/chat_swipe_message.dart';
import 'package:tolii/modules/chat/widgets/chat_system_pill.dart';
import 'package:tolii/modules/chat/widgets/chat_tab_slider.dart';
import 'package:tolii/modules/chat/widgets/toli_chat_wallpaper.dart';
import 'package:tolii/repositories/community_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Modular MVP Chat Features Tests', () {
    test('1. ChatHubPresenter strictly filters out expired, cancelled, completed, and orphaned activity chats', () {
      final futureDate = DateTime.now().add(const Duration(hours: 5));
      final pastDate = DateTime.now().subtract(const Duration(hours: 5));

      final activeMatch = ActivityModel(
        id: 'act_active',
        title: 'Active Cricket',
        subtitle: 'Today · 7 PM',
        iconAsset: AppAssets.actBoxCricket,
        skillLevel: SkillLevel.allLevels,
        joinedPlayers: 4,
        totalPlayers: 8,
        pricePerPerson: 100,
        hostId: 'u1',
        date: futureDate,
        status: 'scheduled',
      );
      final expiredMatch = activeMatch.copyWith(
        id: 'act_expired',
        title: 'Expired Cricket',
        date: pastDate,
      );
      final cancelledMatch = activeMatch.copyWith(
        id: 'act_cancelled',
        title: 'Cancelled Match',
        status: 'cancelled',
      );
      final completedMatch = activeMatch.copyWith(
        id: 'act_completed',
        title: 'Completed Match',
        status: 'completed',
      );

      final conversations = [
        ActivityConversationSummary(
          id: 'act_active',
          activityId: 'act_active',
          title: 'Active Cricket Chat',
          lastMessage: 'See you all',
          participantCount: 4,
          isActive: true,
        ),
        ActivityConversationSummary(
          id: 'act_expired',
          activityId: 'act_expired',
          title: 'Expired Cricket Chat',
          lastMessage: 'Ended',
          participantCount: 4,
          isActive: true,
        ),
        ActivityConversationSummary(
          id: 'act_orphaned_deleted',
          activityId: 'act_orphaned_deleted',
          title: 'Deleted Activity Chat',
          lastMessage: 'Ghost',
          participantCount: 2,
          isActive: true,
        ),
      ];

      final result = ChatHubPresenter.buildActiveActivityGroups(
        activeUserActivities: [activeMatch, expiredMatch, cancelledMatch, completedMatch],
        conversations: conversations,
        currentUid: 'u1',
      );

      expect(result.length, equals(1));
      expect(result.first.id, equals('act_active'));
      expect(result.first.title, equals('Active Cricket Chat'));
    });

    test('2. ChatMessageModel computes WhatsApp delivery ticks (sent, delivered, read)', () {
      const sentOnly = ChatMessageModel(
        id: 'm1',
        senderId: 'u1',
        sender: 'You',
        text: 'Hello',
        time: '10:00 AM',
        isMe: true,
        deliveredTo: ['u1'],
        readBy: ['u1'],
      );
      const delivered = ChatMessageModel(
        id: 'm2',
        senderId: 'u1',
        sender: 'You',
        text: 'Hello',
        time: '10:01 AM',
        isMe: true,
        deliveredTo: ['u1', 'u2'],
        readBy: ['u1'],
      );
      const readByOther = ChatMessageModel(
        id: 'm3',
        senderId: 'u1',
        sender: 'You',
        text: 'Hello',
        time: '10:02 AM',
        isMe: true,
        deliveredTo: ['u1', 'u2'],
        readBy: ['u1', 'u2'],
      );

      expect(sentOnly.deliveryStatus, equals(ChatMessageDeliveryStatus.sent));
      expect(delivered.deliveryStatus, equals(ChatMessageDeliveryStatus.delivered));
      expect(readByOther.deliveryStatus, equals(ChatMessageDeliveryStatus.read));
    });

    testWidgets('3. ChatMessageTicks renders single tick, double grey tick, and double blue tick',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                ChatMessageTicks(status: ChatMessageDeliveryStatus.sent),
                ChatMessageTicks(status: ChatMessageDeliveryStatus.delivered),
                ChatMessageTicks(status: ChatMessageDeliveryStatus.read),
              ],
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.done_rounded), findsOneWidget);
      expect(find.byIcon(Icons.done_all_rounded), findsNWidgets(2));
      final icons = tester.widgetList<Icon>(find.byIcon(Icons.done_all_rounded)).toList();
      expect(icons[0].color, equals(const Color(0xFF94A3B8)));
      expect(icons[1].color, equals(const Color(0xFF0EA5E9)));
    });

    testWidgets('4. ChatSystemPill renders centered member join/leave system notice',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ChatSystemPill(text: 'Kuldip joined the group'),
          ),
        ),
      );

      expect(find.text('Kuldip joined the group'), findsOneWidget);
      expect(find.byType(Center), findsOneWidget);
    });

    testWidgets('5. ChatTabSlider switches between Activities and Communities tabs',
        (WidgetTester tester) async {
      var activeTab = ChatFilterTab.activities;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: ChatTabSlider(
                selectedTab: activeTab,
                activityCount: 3,
                communityCount: 2,
                onTabChanged: (t) => setState(() => activeTab = t),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Activities'), findsOneWidget);
      expect(find.text('Communities'), findsOneWidget);

      await tester.tap(find.text('Communities'));
      await tester.pumpAndSettle();
      expect(activeTab, equals(ChatFilterTab.communities));
    });

    testWidgets('6. ChatPollBubble renders options, counts, percentages, and fires vote callback',
        (WidgetTester tester) async {
      String? votedOptionId;
      const poll = ChatPollData(
        question: 'Which ground today?',
        options: [
          ChatPollOption(id: 'opt_0', text: 'Sidsar Turf'),
          ChatPollOption(id: 'opt_1', text: 'Nilambag Court'),
        ],
        votes: {
          'u1': ['opt_0'],
          'u2': ['opt_0'],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatPollBubble(
              poll: poll,
              currentUid: 'u1',
              isMe: false,
              onVoteOption: (id) => votedOptionId = id,
            ),
          ),
        ),
      );

      expect(find.text('Which ground today?'), findsOneWidget);
      expect(find.text('Sidsar Turf'), findsOneWidget);
      expect(find.text('2 (100%)'), findsOneWidget);
      expect(find.text('0 (0%)'), findsOneWidget);
      expect(find.text('2 votes'), findsOneWidget);

      await tester.tap(find.text('Nilambag Court'));
      await tester.pump();
      expect(votedOptionId, equals('opt_1'));
    });

    testWidgets('7. ChatLocationBubble and ChatAttachmentSheet render location, photo, and poll actions without video',
        (WidgetTester tester) async {
      var openedMap = false;
      var openedGoogleMaps = false;
      var tappedPoll = false;
      var tappedLocation = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ChatLocationBubble(
                  location: const ChatLocationData(
                    latitude: 21.7645,
                    longitude: 72.1519,
                    name: 'Sidsar Turf',
                    address: 'Bhavnagar',
                  ),
                  isMe: false,
                  onTap: () => openedMap = true,
                  onOpenGoogleMaps: () => openedGoogleMaps = true,
                ),
                ChatAttachmentSheet(
                  onCameraPhoto: () {},
                  onGalleryPhoto: () {},
                  onPoll: () => tappedPoll = true,
                  onLocation: () => tappedLocation = true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Sidsar Turf'), findsOneWidget);
      expect(find.text('Open in Google Maps'), findsOneWidget);
      expect(find.text('Poll (Vote)'), findsOneWidget);
      expect(find.text('Location'), findsOneWidget);
      expect(find.text('Video'), findsNothing);

      await tester.tap(find.text('Sidsar Turf'));
      await tester.tap(find.text('Open in Google Maps'));
      await tester.tap(find.text('Poll (Vote)'));
      await tester.tap(find.text('Location'));
      await tester.pump();

      expect(openedMap, isTrue);
      expect(openedGoogleMaps, isTrue);
      expect(tappedPoll, isTrue);
      expect(tappedLocation, isTrue);
    });

    testWidgets('8. ActivityGroupDetailScreen shows activity details, host approval notice, members, and single Share Link CTA',
        (WidgetTester tester) async {
      final activity = ActivityModel(
        id: 'act_group_info_1',
        title: 'Evening Box Cricket',
        subtitle: 'Today · 6:00 PM',
        iconAsset: AppAssets.actBoxCricket,
        skillLevel: SkillLevel.allLevels,
        joinedPlayers: 2,
        totalPlayers: 8,
        pricePerPerson: 150,
        date: DateTime.now().add(const Duration(hours: 3)),
        venueName: 'Sidsar Arena',
        city: 'Bhavnagar',
        note: 'Bring sports shoes',
      );
      final participants = [
        const PlayerModel(
          id: 'host_1',
          name: 'Aarav',
          role: 'HOST',
          skill: 'Host',
          isHost: true,
        ),
        const PlayerModel(
          id: 'member_2',
          name: 'Kuldip',
          role: 'MEMBER',
          skill: 'Intermediate',
          isHost: false,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: ActivityGroupDetailScreen(
            activityId: 'act_group_info_1',
            fallbackTitle: 'Evening Box Cricket Chat',
            avatarInitials: 'EB',
            initialActivity: activity,
            initialParticipants: participants,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Activity Group Info'), findsOneWidget);
      expect(find.text('Evening Box Cricket'), findsOneWidget);
      expect(find.text('Share Link'), findsOneWidget);
      expect(find.text('View Activity'), findsOneWidget);
      expect(find.text('Host approval required for shared link joins'), findsOneWidget);
      expect(find.text('Aarav'), findsOneWidget);
      expect(find.text('Kuldip'), findsOneWidget);
    });

    testWidgets('9. ChatMediaBubble decodes data:image base64 URIs via Image.memory fallback',
        (WidgetTester tester) async {
      const tinyPngDataUri =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

      const msg = ChatMessageModel(
        id: 'msg_media_1',
        sender: 'Aarav',
        text: 'Photo',
        time: '5:30 PM',
        isMe: true,
        type: 'image',
        mediaUrl: tinyPngDataUri,
        imageUrl: tinyPngDataUri,
        mediaMimeType: 'image/png',
        mediaName: 'photo.png',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ChatMediaBubble(message: msg),
          ),
        ),
      );
      await tester.pump();

      final imageWidget = tester.widget<Image>(find.byType(Image));
      final provider = imageWidget.image;
      final underlying = provider is ResizeImage ? provider.imageProvider : provider;
      expect(underlying, isA<MemoryImage>());
    });

    test('10. ChatMessageModel preserves replyToMessageId, replyTo metadata, and sending status', () {
      final msg = ChatMessageModel.fromJson(
        {
          'id': 'm_reply_1',
          'clientTempId': 'tmp_123',
          'roomId': 'room_1',
          'senderId': 'u1',
          'senderName': 'Vatsal',
          'text': 'Count me in!',
          'type': 'text',
          'deliveryStatus': 'sending',
          'replyToMessageId': 'm_orig_1',
          'replyTo': {
            'messageId': 'm_orig_1',
            'senderId': 'u1',
            'senderName': 'You',
            'text': 'Match at 7 PM?',
            'type': 'text',
          },
          'createdAt': '2026-12-23T04:00:00.000Z',
        },
        currentUid: 'u1',
      );

      expect(msg.clientTempId, equals('tmp_123'));
      expect(msg.isSending, isTrue);
      expect(msg.deliveryStatus, equals(ChatMessageDeliveryStatus.sending));
      expect(msg.replyToMessageId, equals('m_orig_1'));
      expect(msg.replyTo?.senderName, equals('You'));
      expect(msg.replyTo?.displayText, equals('Match at 7 PM?'));

      final json = msg.toJson();
      expect(json['replyToMessageId'], equals('m_orig_1'));
      expect((json['replyTo'] as Map)['text'], equals('Match at 7 PM?'));
    });

    testWidgets('11. ToliChatWallpaper, ChatReplyPreviewCard, and ChatSwipeMessage work smoothly',
        (WidgetTester tester) async {
      bool cancelled = false;
      bool replied = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ToliChatWallpaper(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ChatReplyPreviewCard(
                    preview: const ChatReplyPreview(
                      messageId: 'orig_1',
                      senderName: 'Aarav',
                      text: 'Bringing extra balls',
                    ),
                    onCancel: () => cancelled = true,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 320,
                    height: 60,
                    child: ChatSwipeMessage(
                      timestamp: '7:15 PM',
                      onReply: () => replied = true,
                      child: Container(
                        color: Colors.white,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: const Text('Swipe me'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Aarav'), findsOneWidget);
      expect(find.text('Bringing extra balls'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(cancelled, isTrue);

      // Swipe right triggers reply
      await tester.drag(find.text('Swipe me'), const Offset(90, 0));
      await tester.pumpAndSettle();
      expect(replied, isTrue);

      // Swipe left reveals send timestamp
      final gesture = await tester.startGesture(tester.getCenter(find.text('Swipe me')));
      await gesture.moveBy(const Offset(-60, 0));
      await tester.pump();
      expect(find.text('7:15 PM'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    test('12. resolveChatWallpaperTheme selects distinct community doodle themes', () {
      expect(resolveChatWallpaperTheme(title: 'Sunday Football Club'), ChatWallpaperTheme.football);
      expect(resolveChatWallpaperTheme(title: 'Box Cricket Bhavnagar'), ChatWallpaperTheme.cricket);
      expect(resolveChatWallpaperTheme(title: 'Badminton Smashers'), ChatWallpaperTheme.badminton);
      expect(resolveChatWallpaperTheme(title: 'Morning Runners'), ChatWallpaperTheme.fitness);
      expect(resolveChatWallpaperTheme(title: 'Coffee & Cafés'), ChatWallpaperTheme.cafe);
      expect(resolveChatWallpaperTheme(title: 'Sunset Photography Walk'), ChatWallpaperTheme.outings);
      expect(resolveChatWallpaperTheme(title: 'Acoustic Music Jam'), ChatWallpaperTheme.music);
      expect(resolveChatWallpaperTheme(title: 'Bhavnagar Locals'), ChatWallpaperTheme.general);
    });

    testWidgets('13. Coordinated timestamp swipe moves multiple messages together via shared offset',
        (WidgetTester tester) async {
      final sharedOffset = ValueNotifier<double>(0.0);
      addTearDown(sharedOffset.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 320,
                  height: 50,
                  child: ChatSwipeMessage(
                    timestamp: '6:01 PM',
                    onReply: () {},
                    sharedTimestampOffset: sharedOffset,
                    onSharedTimestampDragUpdate: (dx) => sharedOffset.value = (sharedOffset.value + dx).clamp(-68.0, 0.0),
                    onSharedTimestampDragEnd: () => sharedOffset.value = 0.0,
                    child: const Text('Msg A'),
                  ),
                ),
                SizedBox(
                  width: 320,
                  height: 50,
                  child: ChatSwipeMessage(
                    timestamp: '6:02 PM',
                    onReply: () {},
                    sharedTimestampOffset: sharedOffset,
                    onSharedTimestampDragUpdate: (dx) => sharedOffset.value = (sharedOffset.value + dx).clamp(-68.0, 0.0),
                    onSharedTimestampDragEnd: () => sharedOffset.value = 0.0,
                    child: const Text('Msg B'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(tester.getCenter(find.text('Msg A')));
      await gesture.moveBy(const Offset(-56, 0));
      await tester.pump();

      // Both timestamps appear simultaneously!
      expect(find.text('6:01 PM'), findsOneWidget);
      expect(find.text('6:02 PM'), findsOneWidget);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(sharedOffset.value, 0.0);
    });
  });
}
