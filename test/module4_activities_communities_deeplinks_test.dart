import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/constants/app_assets.dart';
import 'package:tolii/controllers/activities_controller.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/models/activity_model.dart';
import 'package:tolii/modules/activities/services/activities_api_service.dart';
import 'package:tolii/modules/communities/controllers/communities_controller.dart';
import 'package:tolii/modules/communities/services/communities_api_service.dart';
import 'package:tolii/services/deep_link_service.dart';
import 'package:tolii/views/community_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ApiClient buildClient(
    Future<http.Response> Function(http.Request request) handler, {
    String? accessToken = 'tok_mod4_user',
    String? userId = 'user_mod4_1',
  }) {
    return ApiClient(
      tokenStorage: MemoryTokenStorage(
        accessToken: accessToken,
        refreshToken: accessToken != null ? 'refresh_mod4' : null,
        userId: userId,
      ),
      httpClient: MockClient(handler),
    );
  }

  Map<String, dynamic> sampleActivityJson({
    String id = 'act_sidsar_1',
    String hostId = 'host_1',
    String membershipStatus = 'none',
    bool isInviteOnly = false,
    List<Map<String, dynamic>>? participants,
    List<Map<String, dynamic>>? pendingRequests,
  }) {
    final startMs = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
    return {
      'id': id,
      'title': 'Evening Box Cricket',
      'subtitle': 'Sports Arena Sidsar · 7:00 PM',
      'sportCategory': 'boxCricket',
      'skillLevel': 'Intermediate',
      'joinedPlayers': participants?.length ?? 4,
      'totalPlayers': 10,
      'pricePerPerson': 150,
      'venueId': 'venue_sidsar_arena',
      'venueName': 'Sports Arena Sidsar',
      'venueLocation': 'Sidsar Road, Bhavnagar',
      'venueConfirmed': true,
      'city': 'Bhavnagar',
      'latitude': 21.7235,
      'longitude': 72.1319,
      'distanceKm': 1.8,
      'startTimestampMs': startMs,
      'durationMinutes': 60,
      'hostId': hostId,
      'hostName': 'Kuldipsinh',
      'hostUsername': 'kuldip',
      'isInviteOnly': isInviteOnly,
      'allowWaitlist': true,
      'isPrivate': false,
      'status': 'upcoming',
      'linkedBookingId': 'bk_turf_99',
      'membershipStatus': membershipStatus,
      'participants': ?participants,
      'pendingRequests': ?pendingRequests,
    };
  }

  group('Module 4: Activities, Communities & Deep Links REST Tests', () {
    test('1. ActivitiesApiService lists explore activities with filters and parses DTOs', () async {
      Uri? capturedUri;
      final client = buildClient((request) async {
        capturedUri = request.url;
        if (request.url.path == '/api/activities') {
          return http.Response(
            jsonEncode({
              'success': true,
              'activities': [sampleActivityJson()],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final api = ActivitiesApiService(client: client);
      final results = await api.listExploreActivities(
        city: 'Bhavnagar',
        sport: 'Box Cricket',
        date: '2026-12-25',
        lat: 21.76,
        lng: 72.15,
        radiusKm: 25,
        search: 'Sidsar',
        includeMine: false,
        currentUid: 'user_mod4_1',
      );

      expect(capturedUri?.path, equals('/api/activities'));
      expect(capturedUri?.queryParameters['city'], equals('Bhavnagar'));
      expect(capturedUri?.queryParameters['sport'], equals('Box Cricket'));
      expect(capturedUri?.queryParameters['date'], equals('2026-12-25'));
      expect(capturedUri?.queryParameters['radiusKm'], equals('25.0'));
      expect(capturedUri?.queryParameters['search'], equals('Sidsar'));
      expect(capturedUri?.queryParameters['includeMine'], equals('false'));

      expect(results, hasLength(1));
      expect(results.first.venueId, equals('venue_sidsar_arena'));
      expect(results.first.linkedBookingId, equals('bk_turf_99'));
      expect(results.first.distanceKm, equals(1.8));
      expect(results.first.sportCategory, equals(SportCategory.boxCricket));
    });

    test('2. listMyActivities & getActivityDetail parse hosted/joined/pending, players, and membershipStatus',
        () async {
      final client = buildClient((request) async {
        if (request.url.path == '/api/activities/mine') {
          return http.Response(
            jsonEncode({
              'success': true,
              'hosted': [sampleActivityJson(id: 'act_host_1', hostId: 'user_mod4_1')],
              'upcomingJoined': [
                sampleActivityJson(id: 'act_joined_2', membershipStatus: 'joined')
              ],
              'pendingRequests': [
                sampleActivityJson(id: 'act_req_3', membershipStatus: 'pending')
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/activities/act_host_1') {
          return http.Response(
            jsonEncode({
              'success': true,
              'activity': sampleActivityJson(
                id: 'act_host_1',
                hostId: 'user_mod4_1',
                membershipStatus: 'host',
                participants: [
                  {
                    'userId': 'user_mod4_1',
                    'name': 'Kuldipsinh',
                    'username': 'kuldip',
                    'role': 'host',
                    'isHost': true,
                  },
                  {
                    'userId': 'player_2',
                    'name': 'Rajveer',
                    'username': 'rajveer',
                    'role': 'player',
                    'isHost': false,
                  },
                ],
                pendingRequests: [
                  {
                    'uid': 'req_user_9',
                    'userName': 'Harsh',
                    'userUsername': 'harsh',
                    'viaShareLink': true,
                    'status': 'pending',
                  },
                ],
              ),
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final api = ActivitiesApiService(client: client);
      final mine = await api.listMyActivities(currentUid: 'user_mod4_1');
      expect(mine.hosted.single.id, equals('act_host_1'));
      expect(mine.upcomingJoined.single.id, equals('act_joined_2'));
      expect(mine.pendingRequests.single.id, equals('act_req_3'));

      final detail = await api.getActivityDetail('act_host_1', currentUid: 'user_mod4_1');
      expect(detail, isNotNull);
      expect(detail!.membershipStatus, equals(ActivityMembershipStatus.host));
      expect(detail.players, hasLength(2));
      expect(detail.players!.first.isHost, isTrue);
      expect(detail.pendingRequests, hasLength(1));
      expect(detail.pendingRequests!.first.userName, equals('Harsh'));
      expect(detail.pendingRequests!.first.viaShareLink, isTrue);
    });

    test('3. createActivity sends linkedBookingId; updateActivity & cancelActivity call PATCH/cancel',
        () async {
      Map<String, dynamic>? createBody;
      String? updatedTitle;
      bool cancelled = false;

      final client = buildClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/activities') {
          createBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'success': true, 'activity': sampleActivityJson(id: 'act_created_1')}),
            201,
          );
        }
        if (request.method == 'PATCH' && request.url.path == '/api/activities/act_created_1') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          updatedTitle = body['title'] as String?;
          return http.Response(
            jsonEncode({
              'success': true,
              'activity': {
                ...sampleActivityJson(id: 'act_created_1'),
                'title': updatedTitle,
              },
            }),
            200,
          );
        }
        if (request.method == 'POST' && request.url.path == '/api/activities/act_created_1/cancel') {
          cancelled = true;
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response('{}', 404);
      });

      final api = ActivitiesApiService(client: client);
      final draft = ActivityModel(
        id: '',
        title: 'Turf Box Cricket',
        subtitle: 'Sports Arena Sidsar',
        iconAsset: AppAssets.actBoxCricket,
        sportCategory: SportCategory.boxCricket,
        joinedPlayers: 1,
        totalPlayers: 10,
        pricePerPerson: 120,
        skillLevel: SkillLevel.intermediate,
        venueId: 'venue_sidsar_arena',
        venueName: 'Sports Arena Sidsar',
        venueConfirmed: true,
        city: 'Bhavnagar',
        hostId: 'user_mod4_1',
        date: DateTime.now().add(const Duration(days: 2)),
      );

      final created = await api.createActivity(
        activity: draft,
        linkedBookingId: 'bk_turf_99',
      );
      expect(createBody?['linkedBookingId'], equals('bk_turf_99'));
      expect(createBody?['venueId'], equals('venue_sidsar_arena'));
      expect(created.id, equals('act_created_1'));

      final updated = await api.updateActivity(created.copyWith(title: 'Updated Box Cricket'));
      expect(updatedTitle, equals('Updated Box Cricket'));
      expect(updated.title, equals('Updated Box Cricket'));

      final cancelOk = await api.cancelActivity('act_created_1');
      expect(cancelled, isTrue);
      expect(cancelOk, isTrue);
    });

    test('4. joinActivity handles open join, waitlist opt-in, 403 INVITE_ONLY, 409 TIME_CONFLICT, 409 ACTIVITY_FULL',
        () async {
      final client = buildClient((request) async {
        if (request.url.path == '/api/activities/act_open/join') {
          return http.Response(
            jsonEncode({'success': true, 'waitlisted': false, 'activity': sampleActivityJson(id: 'act_open')}),
            200,
          );
        }
        if (request.url.path == '/api/activities/act_invite/join') {
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'INVITE_ONLY',
              'message': 'This activity requires host approval. Send a join request instead.',
            }),
            403,
          );
        }
        if (request.url.path == '/api/activities/act_conflict/join') {
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'TIME_CONFLICT',
              'message': 'Overlaps with Morning Pickleball.',
              'details': {
                'conflictingActivityId': 'act_prev_8',
                'conflictingActivityTitle': 'Morning Pickleball',
              },
            }),
            409,
          );
        }
        if (request.url.path == '/api/activities/act_full/join') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['optInWaitlist'] == true) {
            return http.Response(
              jsonEncode({
                'success': true,
                'waitlisted': true,
                'activity': sampleActivityJson(id: 'act_full', membershipStatus: 'waitlisted'),
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'ACTIVITY_FULL',
              'message': 'Activity is currently full.',
            }),
            409,
          );
        }
        return http.Response('{}', 404);
      });

      final api = ActivitiesApiService(client: client);

      final joined = await api.joinActivity(activityId: 'act_open');
      expect(joined.success, isTrue);
      expect(joined.code, equals('JOINED'));
      expect(joined.status, equals('joined'));

      final inviteOnly = await api.joinActivity(activityId: 'act_invite');
      expect(inviteOnly.success, isFalse);
      expect(inviteOnly.code, equals('INVITE_ONLY'));

      final conflict = await api.joinActivity(activityId: 'act_conflict');
      expect(conflict.success, isFalse);
      expect(conflict.code, equals('TIME_CONFLICT'));
      expect(conflict.conflictingActivityId, equals('act_prev_8'));
      expect(conflict.conflictingActivityTitle, equals('Morning Pickleball'));

      final full = await api.joinActivity(activityId: 'act_full');
      expect(full.success, isFalse);
      expect(full.code, equals('ACTIVITY_FULL'));
      expect(full.allowWaitlist, isTrue);

      final waitlisted = await api.joinActivity(activityId: 'act_full', optInWaitlist: true);
      expect(waitlisted.success, isTrue);
      expect(waitlisted.code, equals('WAITLISTED'));
      expect(waitlisted.status, equals('waitlisted'));
    });

    test('5. requestJoinActivity, respondToJoinRequest, leaveActivity, fetchPublicActivity & trackShareEvent work',
        () async {
      final eventsLogged = <String>[];
      final client = buildClient((request) async {
        if (request.url.path == '/api/activities/act_1/request-join') {
          return http.Response(
            jsonEncode({'success': true, 'status': 'pending'}),
            200,
          );
        }
        if (request.url.path == '/api/activities/act_1/respond-request') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'success': true, 'accepted': body['accept'] == true}),
            200,
          );
        }
        if (request.url.path == '/api/activities/act_1/leave') {
          return http.Response(
            jsonEncode({'success': true, 'wasParticipant': true}),
            200,
          );
        }
        if (request.url.path == '/api/activities/act_1/public') {
          return http.Response(
            jsonEncode({
              'success': true,
              'availabilityState': 'OPEN',
              'activity': sampleActivityJson(id: 'act_1'),
            }),
            200,
          );
        }
        if (request.url.path == '/api/activities/missing_id/public') {
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'NOT_FOUND',
              'message': 'This activity link is invalid or was removed.',
            }),
            404,
          );
        }
        if (request.url.path == '/api/activities/act_1/share-events') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          eventsLogged.add(body['eventType'].toString());
          return http.Response(jsonEncode({'success': true}), 201);
        }
        return http.Response('{}', 404);
      });

      final api = ActivitiesApiService(client: client);

      final reqRes = await api.requestJoinActivity(activityId: 'act_1', viaShareLink: true);
      expect(reqRes.success, isTrue);
      expect(reqRes.status, equals('pending'));

      final acceptRes = await api.respondToJoinRequest(
        activityId: 'act_1',
        targetUid: 'player_9',
        accept: true,
      );
      expect(acceptRes.success, isTrue);
      expect(acceptRes.code, equals('ACCEPTED'));

      final leaveRes = await api.leaveActivity(activityId: 'act_1');
      expect(leaveRes.success, isTrue);
      expect(leaveRes.chatSystemEventLogged, isTrue);

      final pubFound = await api.fetchPublicActivity('act_1');
      expect(pubFound.found, isTrue);
      expect(pubFound.availabilityState, equals('OPEN'));
      expect(pubFound.activity?.id, equals('act_1'));

      final pubMissing = await api.fetchPublicActivity('missing_id');
      expect(pubMissing.found, isFalse);
      expect(pubMissing.availabilityState, equals('NOT_FOUND'));

      await api.trackShareEvent(activityId: 'act_1', eventType: 'link_opened');
      await api.trackShareEvent(activityId: 'act_1', eventType: 'join_succeeded');
      expect(eventsLogged, equals(['link_opened', 'join_succeeded']));
    });

    test('6. CommunitiesApiService & CommunitiesController load, join, leave and cache dynamically',
        () async {
      bool joinedCycling = false;
      final client = buildClient((request) async {
        if (request.url.path == '/api/communities') {
          return http.Response(
            jsonEncode({
              'success': true,
              'joinedCommunities': [
                {
                  'id': 'comm_cricket',
                  'title': 'Bhavnagar Cricket',
                  'description': 'Box & turf cricket',
                  'avatarInitials': 'BC',
                  'memberCount': 140,
                  'isJoined': true,
                },
                if (joinedCycling)
                  {
                    'id': 'comm_cycling',
                    'title': 'Cycling Crew',
                    'description': 'Sunday rides',
                    'avatarInitials': 'CC',
                    'memberCount': 61,
                    'isJoined': true,
                  },
              ],
              'discoverCommunities': [
                if (!joinedCycling)
                  {
                    'id': 'comm_cycling',
                    'title': 'Cycling Crew',
                    'description': 'Sunday rides',
                    'avatarInitials': 'CC',
                    'memberCount': 60,
                    'isJoined': false,
                  },
              ],
            }),
            200,
          );
        }
        if (request.method == 'POST' && request.url.path == '/api/communities/comm_cycling/join') {
          joinedCycling = true;
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (request.method == 'POST' && request.url.path == '/api/communities/comm_cycling/leave') {
          joinedCycling = false;
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response('{}', 404);
      });

      final controller = CommunitiesController.instance;
      controller.configureForTest(apiService: CommunitiesApiService(client: client));
      addTearDown(() => controller.configureForTest(apiService: CommunitiesApiService()));

      await controller.loadCommunities();
      expect(controller.joinedCommunities.map((e) => e.id), equals(['comm_cricket']));
      expect(controller.discoverCommunities.map((e) => e.id), equals(['comm_cycling']));

      final joinOk = await controller.joinCommunity('comm_cycling');
      expect(joinOk, isTrue);
      expect(controller.joinedCommunities.map((e) => e.id), contains('comm_cycling'));
      expect(controller.discoverCommunities, isEmpty);
      expect(controller.lookupCachedCommunity('comm_cycling')?.title, equals('Cycling Crew'));

      final leaveOk = await controller.leaveCommunity('comm_cycling');
      expect(leaveOk, isTrue);
      expect(controller.discoverCommunities.map((e) => e.id), equals(['comm_cycling']));
    });

    test('7. DeepLinkService builds https://tolii.in/g URLs, prefers shareUrl, and parses /g/ & /activity/ links',
        () {
      expect(
        DeepLinkService.buildActivityShareUrl('act_909'),
        equals('https://tolii.in/g/act_909'),
      );
      expect(
        DeepLinkService.buildActivityShareUrl(
          'act_909',
          shareUrl: 'https://tolii.in/g/srv_909',
        ),
        equals('https://tolii.in/g/srv_909'),
      );
      expect(
        DeepLinkService.extractActivityId('https://tolii.in/g/act_909?ref=wa'),
        equals('act_909'),
      );
      expect(
        DeepLinkService.extractActivityId('https://api.tolii.in/activity/act_909?ref=wa'),
        equals('act_909'),
      );
      expect(
        DeepLinkService.extractActivityId('https://tolli-app.onrender.com/activity/legacy_12'),
        equals('legacy_12'),
      );
      expect(
        DeepLinkService.extractActivityId('tolii://activity/scheme_42'),
        equals('scheme_42'),
      );
      expect(
        DeepLinkService.extractActivityId('tolii://g/scheme_g'),
        equals('scheme_g'),
      );
      expect(
        DeepLinkService.extractActivityId('tolli://activity/scheme_legacy'),
        equals('scheme_legacy'),
      );
      expect(
        DeepLinkService.extractActivityId('https://evil.example.com/activity/bad_id'),
        isNull,
      );
    });

    testWidgets('8. CommunityScreen renders live CommunitiesController data and Activity slider tabs',
        (WidgetTester tester) async {
      final client = buildClient((request) async {
        if (request.url.path == '/api/communities') {
          return http.Response(
            jsonEncode({
              'success': true,
              'joinedCommunities': [
                {
                  'id': 'comm_pickleball',
                  'title': 'Sidsar Pickleball Club',
                  'description': 'Morning & evening rallies',
                  'avatarInitials': 'SP',
                  'memberCount': 92,
                  'isJoined': true,
                },
              ],
              'discoverCommunities': [
                {
                  'id': 'comm_run',
                  'title': 'Coastal Runners',
                  'description': '5K Sunday runs',
                  'avatarInitials': 'CR',
                  'memberCount': 55,
                  'isJoined': false,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      CommunitiesController.instance.configureForTest(
        apiService: CommunitiesApiService(client: client),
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
          id: 'act_mod4_chat_1',
          title: 'Module 4 Turf Match',
          subtitle: 'Tonight · 8:00 PM · Sidsar',
          iconAsset: AppAssets.actBoxCricket,
          joinedPlayers: 3,
          totalPlayers: 10,
          pricePerPerson: 100,
          skillLevel: SkillLevel.allLevels,
          isHost: true,
          hostId: 'host_mod4',
          date: DateTime.now().add(const Duration(hours: 3)),
        ),
      );

      await tester.pumpWidget(const MaterialApp(home: CommunityScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Module 4 Turf Match Chat'), findsOneWidget);

      await tester.tap(find.text('Communities'));
      await tester.pumpAndSettle();

      expect(find.text('Sidsar Pickleball Club'), findsOneWidget);
      expect(find.text('Coastal Runners'), findsOneWidget);
    });
  });
}
