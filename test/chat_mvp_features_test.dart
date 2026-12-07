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
import 'package:tolii/modules/chat/widgets/chat_system_pill.dart';
import 'package:tolii/modules/chat/widgets/chat_tab_slider.dart';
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

    testWidgets('7. ChatLocationBubble and ChatAttachmentSheet render location, media, and poll actions',
        (WidgetTester tester) async {
      var openedMap = false;
      var openedGoogleMaps = false;
      var tappedVideo = false;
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
                  onVideo: () => tappedVideo = true,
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
      expect(find.text('Video'), findsOneWidget);

      await tester.tap(find.text('Sidsar Turf'));
      await tester.tap(find.text('Open in Google Maps'));
      await tester.tap(find.text('Video'));
      await tester.tap(find.text('Poll (Vote)'));
      await tester.tap(find.text('Location'));
      await tester.pump();

      expect(openedMap, isTrue);
      expect(openedGoogleMaps, isTrue);
      expect(tappedVideo, isTrue);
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
      expect(imageWidget.image, isA<MemoryImage>());
    });
  });
}
