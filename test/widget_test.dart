import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/main.dart';
import 'package:tolii/constants/app_assets.dart';
import 'package:tolii/controllers/activities_controller.dart';
import 'package:tolii/controllers/notification_controller.dart';
import 'package:tolii/models/activity_model.dart';
import 'package:tolii/models/notification_model.dart';
import 'package:tolii/modules/communities/controllers/communities_controller.dart';
import 'package:tolii/modules/communities/services/communities_api_service.dart';
import 'package:tolii/views/community_screen.dart';
import 'package:tolii/views/home_screen.dart';
import 'package:tolii/views/nearby_activities_screen.dart';
import 'package:tolii/views/notifications_screen.dart';
import 'package:tolii/widgets/custom_bottom_nav_bar.dart';
import 'package:tolii/widgets/date_picker_bottom_sheet.dart';
import 'package:tolii/widgets/filters_bottom_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App loads correctly', (WidgetTester tester) async {
    await tester.pumpWidget(const ToliiApp());
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(ToliiApp), findsOneWidget);
  });

  testWidgets('HomeScreen renders floating overlay nav bar and switches tabs',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Home Tab Content & Floating Nav Bar
    expect(find.text('What are you up for?'), findsOneWidget);
    expect(find.byType(CustomBottomNavBar), findsOneWidget);

    // Tap on Activities Icon (2nd icon)
    final activitiesIcon = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == AppAssets.activitiesNavPng,
    );
    expect(activitiesIcon, findsOneWidget);
    await tester.tap(activitiesIcon);
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Activities Screen Elements
    expect(find.text('Nearby activities'), findsOneWidget);

    // Tap on Venues Icon (4th tab icon)
    final venuesIcon = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == AppAssets.venuesNavPng,
    );
    expect(venuesIcon, findsOneWidget);
    await tester.tap(venuesIcon);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CustomBottomNavBar), findsOneWidget);

    // Tap on Messages/Community Icon (5th tab icon)
    final communityIcon = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == AppAssets.communityNavPng,
    );
    expect(communityIcon, findsOneWidget);
    await tester.tap(communityIcon);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CustomBottomNavBar), findsOneWidget);

    // Tap back on Home Icon
    final homeIcon = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == AppAssets.homeNavPng,
    );
    expect(homeIcon, findsOneWidget);
    await tester.tap(homeIcon);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('What are you up for?'), findsOneWidget);
  });

  testWidgets('FiltersBottomSheet renders all filter sections accurately',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FiltersBottomSheet(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Title
    expect(find.text('Filters'), findsOneWidget);

    // Verify Sections
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('When'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('Skill Level'), findsOneWidget);
    expect(find.text('Players Needed'), findsOneWidget);
    expect(find.text('Price'), findsOneWidget);

    // Verify Chips
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Sports'), findsOneWidget);
    expect(find.text('Fitness'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.text('Any Time'), findsOneWidget);
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Any Level'), findsOneWidget);
    expect(find.text('Beginner'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);

    // Verify Bottom Actions
    expect(find.text('Clear all'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);

    // Test selection
    await tester.tap(find.text('Fitness'));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Clear all'));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('NearbyActivitiesScreen renders all UI elements accurately',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: NearbyActivitiesScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Header
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Bhavnagar'), findsOneWidget);

    // Verify Date selector & Month badge
    final String currentMonth = const ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'][DateTime.now().month - 1];
    expect(find.text(currentMonth), findsWidgets);
    expect(find.text('TODAY'), findsOneWidget);

    // Verify Filter Chips
    expect(find.text('All Activities'), findsOneWidget);
    expect(find.text('Within 25 km'), findsOneWidget);
    expect(find.text('Any time'), findsOneWidget);

    // Verify Section Header
    expect(find.text('Nearby activities'), findsOneWidget);

    // Test Filter Selection Interaction
    await tester.tap(find.text('Within 25 km'));
    await tester.pump(const Duration(milliseconds: 200));
  });

  test('ActivitiesController manages dates and filters correctly', () {
    final controller = ActivitiesController();
    controller.reset();
    expect(controller.selectedDateIndex, 0);
    expect(controller.dates.first.isSelected, isTrue);

    controller.selectDate(2);
    expect(controller.selectedDateIndex, 2);
    expect(controller.dates[2].isSelected, isTrue);
    expect(controller.dates[0].isSelected, isFalse);

    controller.toggleFilter('distance');
    expect(controller.filters.firstWhere((f) => f.id == 'distance').isSelected, isTrue);

    // Past date is clamped to today instead of injecting past dates into strip
    final pastDate = DateTime.now().subtract(const Duration(days: 5));
    controller.selectDateByDateTime(pastDate);
    expect(controller.selectedDateIndex, 0);
  });

  testWidgets('CustomBottomNavBar renders larger 3rd "+" icon (>=30px)',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: CustomBottomNavBar(
            currentIndex: 0,
            onTap: (_) {},
          ),
        ),
      ),
    );

    final addIcon = tester.widget<Icon>(find.byIcon(Icons.add_rounded));
    expect(addIcon.size, greaterThanOrEqualTo(30));

    final venuesImg = tester.widget<Image>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == AppAssets.venuesNavPng,
      ),
    );
    expect(venuesImg.width, equals(24));
    expect(venuesImg.height, equals(24));
  });

  testWidgets('HomeScreen Popular Near You redirects to Venues tab',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(480, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pump(const Duration(milliseconds: 500));

    final popularCard = find.text('Popular around you');
    await tester.dragUntilVisible(
      popularCard,
      find.byType(CustomScrollView).first,
      const Offset(0, -300),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('See all').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Discover'), findsOneWidget);
    expect(find.textContaining('Find places, experiences and people.'), findsOneWidget);
    expect(find.text('Sports'), findsWidgets);
    expect(find.text('Cafés'), findsOneWidget);
    expect(find.text('Outings'), findsOneWidget);
  });

  testWidgets('DatePickerBottomSheet blocks navigating to past months and past dates',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final minDate = DateTime(2026, 12, 10);
    Map<String, dynamic>? pickedResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                pickedResult = await showModalBottomSheet<Map<String, dynamic>>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => DatePickerBottomSheet(
                    initialDate: DateTime(2026, 11, 5), // past date clamps to minDate
                    minDate: minDate,
                  ),
                );
              },
              child: const Text('Open Picker'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Picker'));
    await tester.pumpAndSettle();

    // Clamped to December 2026 (cannot show November 2026)
    expect(find.text('December 2026'), findsOneWidget);

    // Tapping previous-month chevron does not move back to November 2026
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pump();
    expect(find.text('December 2026'), findsOneWidget);

    // Tapping a past day in December (e.g. 5) keeps selection on 10
    await tester.tap(find.text('5').first);
    await tester.pump();
    await tester.ensureVisible(find.text('Confirm'));
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(pickedResult?['date'], DateTime(2026, 12, 10));
  });

  testWidgets('NotificationController removes approved/declined join request and duplicates from NotificationsScreen',
      (WidgetTester tester) async {
    final notifController = NotificationController.instance;
    notifController.setTestNotifications([
      NotificationModel(
        id: 'n1',
        recipientId: 'host_1',
        type: 'join_request',
        title: 'New join request',
        body: 'kuldip solanki requested to join Box Cricket',
        createdAt: DateTime.now(),
        isRead: false,
        relatedActivityId: 'act_1',
        senderId: 'user_kuldip',
        senderName: 'kuldip solanki',
        requestStatus: 'PENDING',
      ),
      NotificationModel(
        id: 'n2',
        recipientId: 'host_1',
        type: 'join_request',
        title: 'New join request',
        body: 'kuldip solanki requested to join Box Cricket',
        createdAt: DateTime.now(),
        isRead: false,
        relatedActivityId: 'act_1',
        senderId: 'user_kuldip',
        senderName: 'kuldip solanki',
        requestStatus: 'PENDING',
      ),
      NotificationModel(
        id: 'n3',
        recipientId: 'host_1',
        type: 'request_accepted',
        title: 'Request accepted!',
        body: 'Your request to join Box Cricket was accepted.',
        createdAt: DateTime.now(),
        isRead: true,
        relatedActivityId: 'act_2',
      ),
    ]);

    await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
    await tester.pump();

    expect(find.text('New join request'), findsNWidgets(2));
    expect(find.text('Request accepted!'), findsOneWidget);

    await notifController.removeJoinRequestNotification(
      notificationId: 'n1',
      activityId: 'act_1',
      senderId: 'user_kuldip',
    );
    await tester.pumpAndSettle();

    expect(find.text('New join request'), findsNothing);
    expect(find.text('Request accepted!'), findsOneWidget);
    expect(notifController.unreadCount, 0);
  });

  testWidgets('CommunityScreen filters search results and shows created activity groups',
      (WidgetTester tester) async {
    final apiClient = ApiClient(
      tokenStorage: MemoryTokenStorage(),
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/communities') {
          return http.Response(
            jsonEncode({
              'success': true,
              'joinedCommunities': [
                {
                  'id': 'sports_games',
                  'title': 'Sports & Games',
                  'description': 'Local turf & court players',
                  'avatarInitials': 'SG',
                  'memberCount': 120,
                  'isJoined': true,
                },
              ],
              'discoverCommunities': [
                {
                  'id': 'cycling_crew',
                  'title': 'Cycling Crew',
                  'description': 'Morning coastal rides',
                  'avatarInitials': 'CC',
                  'memberCount': 85,
                  'isJoined': false,
                },
                {
                  'id': 'weekend_out',
                  'title': 'Weekend Out',
                  'description': 'Weekend meetups & outdoor games',
                  'avatarInitials': 'WO',
                  'memberCount': 64,
                  'isJoined': false,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    CommunitiesController.instance.configureForTest(
      apiService: CommunitiesApiService(client: apiClient),
    );
    addTearDown(() {
      CommunitiesController.instance.configureForTest(
        apiService: CommunitiesApiService(),
      );
    });

    final activitiesController = ActivitiesController();
    activitiesController.reset();
    activitiesController.addActivity(
      ActivityModel(
        id: 'act_group_1',
        title: 'Sunday Box Cricket',
        subtitle: 'Today · 7:00 PM · Sidsar',
        iconAsset: AppAssets.actBoxCricket,
        joinedPlayers: 2,
        totalPlayers: 8,
        pricePerPerson: 100,
        skillLevel: SkillLevel.allLevels,
        isHost: true,
        hostId: 'host_1',
        date: DateTime.now().add(const Duration(hours: 2)),
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: CommunityScreen()));
    await tester.pump();

    // Created active activity group appears under Activities slide tab
    expect(find.text('Sunday Box Cricket Chat'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Sports & Games'), findsNothing);

    // Search within Activities tab
    await tester.enterText(find.byType(TextField), 'Sunday');
    await tester.pump();
    expect(find.text('Sunday Box Cricket Chat'), findsOneWidget);

    // Clear search, switch slide bar to Communities, and verify public communities filtering
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.tap(find.text('Communities'));
    await tester.pumpAndSettle();

    expect(find.text('Sunday Box Cricket Chat'), findsNothing);
    expect(find.text('Sports & Games'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Sports');
    await tester.pump();
    expect(find.text('Sports & Games'), findsOneWidget);
    expect(find.text('Cycling Crew'), findsNothing);
    expect(find.text('Weekend Out'), findsNothing);
  });
}
