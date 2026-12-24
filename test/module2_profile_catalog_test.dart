import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/models/user_profile_model.dart';
import 'package:tolii/modules/auth/controllers/auth_controller.dart';
import 'package:tolii/modules/auth/services/auth_api_service.dart';
import 'package:tolii/modules/catalog/controllers/catalog_controller.dart';
import 'package:tolii/modules/catalog/services/catalog_api_service.dart';
import 'package:tolii/modules/profile/controllers/profile_controller.dart';
import 'package:tolii/modules/profile/services/profile_api_service.dart';
import 'package:tolii/repositories/user_repository.dart';
import 'package:tolii/repositories/username_repository.dart';
import 'package:tolii/views/home_screen.dart';
import 'package:tolii/views/interests_screen.dart';
import 'package:tolii/views/profile_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ProfileController.instance.clear();
  });

  group('Module 2: Profile, Media Upload, Activity Summary & Dynamic Catalog', () {
    test('1. CatalogController fetches /api/catalog/sports, /api/catalog/banners, /api/config & resolves interest slugs', () async {
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/catalog/sports') {
          return http.Response(
            jsonEncode({
              'success': true,
              'exploreCategories': [
                {
                  'id': 'sport_box_cricket',
                  'slug': 'boxCricket',
                  'name': 'Box Cricket',
                  'iconKey': 'box_cricket',
                  'bgHex': '#EFF6FF',
                  'isExploreCategory': true,
                  'isVenueSport': true,
                },
                {
                  'id': 'sport_cafe_hangouts',
                  'slug': 'cafeHangout',
                  'name': 'Cafe Hangouts',
                  'iconKey': 'cafe',
                  'bgHex': '#FFF7ED',
                  'isExploreCategory': true,
                  'isVenueSport': false,
                },
              ],
              'venueSports': [
                {
                  'id': 'sport_box_cricket',
                  'slug': 'boxCricket',
                  'name': 'Box Cricket',
                  'iconKey': 'box_cricket',
                  'isVenueSport': true,
                },
              ],
              'interestOptions': [
                {'id': 'sport_box_cricket', 'slug': 'boxCricket', 'name': 'Box Cricket', 'iconKey': 'box_cricket'},
                {'id': 'sport_badminton', 'slug': 'badminton', 'name': 'Badminton', 'iconKey': 'badminton'},
                {'id': 'sport_cafe_hangouts', 'slug': 'cafeHangout', 'name': 'Cafe Hangouts', 'iconKey': 'cafe'},
              ],
              'sports': [
                {'id': 'sport_box_cricket', 'slug': 'boxCricket', 'name': 'Box Cricket', 'iconKey': 'box_cricket'},
                {'id': 'sport_badminton', 'slug': 'badminton', 'name': 'Badminton', 'iconKey': 'badminton'},
                {'id': 'sport_cafe_hangouts', 'slug': 'cafeHangout', 'name': 'Cafe Hangouts', 'iconKey': 'cafe'},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/catalog/banners') {
          return http.Response(
            jsonEncode({
              'success': true,
              'banners': [
                {
                  'id': 'banner_1',
                  'badge': 'EXPLORE NEARBY',
                  'title': 'Dynamic Turf Special',
                  'subtitle': 'Live banner from MySQL',
                  'gradientStartHex': '#063E9E',
                  'gradientEndHex': '#0284C7',
                  'imageKey': 'banner_explore',
                  'ctaRoute': 'tab:explore',
                  'sortOrder': 1,
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/config') {
          return http.Response(
            jsonEncode({
              'success': true,
              'minSupportedVersion': '1.0.0',
              'latestVersion': '1.2.0',
              'forceUpdate': false,
              'maintenanceMode': false,
              'supportEmail': 'support@tolii.in',
              'razorpayMode': 'live',
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: MemoryTokenStorage(),
        baseUrl: 'https://api.tolii.in',
      );
      final catalog = CatalogController.instance;
      catalog.configureForTest(apiService: CatalogApiService(client: client));

      await catalog.loadCatalog(forceRefresh: true);

      expect(catalog.isLoaded, true);
      expect(catalog.exploreCategories.length, 2);
      expect(catalog.exploreCategories.first.name, 'Box Cricket');
      expect(catalog.banners.length, 1);
      expect(catalog.banners.first.title, 'Dynamic Turf Special');
      expect(catalog.appConfig.latestVersion, '1.2.0');
      expect(catalog.appConfig.razorpayMode, 'live');

      expect(
        catalog.resolveInterestSlugs(['Box Cricket', 'Cricket', 'Cafe Hangouts']),
        ['boxCricket', 'cafeHangout'],
      );
      expect(
        catalog.resolveInterestLabels(['boxCricket', 'cafeHangout']),
        ['Box Cricket', 'Cafe Hangouts'],
      );
    });

    test('2. AuthController.saveProfile uploads local image to /api/media/upload and sends photoUrl + interest slugs to PATCH /api/users/me', () async {
      final tempDir = await Directory.systemTemp.createTemp('tolii_mod2_photo_');
      final photoFile = File('${tempDir.path}/avatar.jpg');
      await photoFile.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      bool uploadedPhoto = false;
      Map<String, dynamic>? patchedBody;

      final storage = MemoryTokenStorage(
        accessToken: 'jwt_access',
        refreshToken: 'jwt_refresh',
        userId: 'u_mysql_1',
      );

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/users/username-available') {
          return http.Response(jsonEncode({'success': true, 'available': true}), 200);
        }
        if (request.url.path == '/api/media/upload') {
          uploadedPhoto = true;
          expect(request.headers['Authorization'], 'Bearer jwt_access');
          final rawBody = latin1.decode(request.bodyBytes);
          expect(rawBody.contains('name="purpose"'), true);
          expect(rawBody.contains('profile_photo'), true);
          return http.Response(
            jsonEncode({
              'success': true,
              'mediaId': 'med_101',
              'url': 'https://api.tolii.in/uploads/profiles/avatar_101.jpg',
              'purpose': 'profile_photo',
            }),
            200,
          );
        }

        if (request.url.path == '/api/users/me' && request.method == 'PATCH') {
          patchedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'user': {
                'id': 'u_mysql_1',
                'firstName': 'Kuldip',
                'lastName': 'Sinh',
                'username': 'kuldipsinh',
                'photoUrl': 'https://api.tolii.in/uploads/profiles/avatar_101.jpg',
                'selectedCity': 'Bhavnagar',
                'gender': 'Male',
                'interests': ['boxCricket', 'cafeHangout'],
                'isProfileComplete': true,
              },
            }),
            200,
          );
        }

        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      final auth = AuthController.instance;
      auth.configureDependencies(
        apiService: AuthApiService(client: client),
        tokenStorage: storage,
        hasActiveJwtSession: true,
        userId: 'u_mysql_1',
      );
      auth.updateUsername('kuldipsinh');

      final ok = await auth.saveProfile(
        firstName: 'Kuldip',
        lastName: 'Sinh',
        location: 'Bhavnagar',
        gender: 'Male',
        profileImagePath: photoFile.path,
        interestedActivities: ['Box Cricket', 'Cafe Hangouts'],
      );

      expect(ok, true, reason: 'authError=${auth.state.authError}, usernameError=${auth.state.usernameError}');
      expect(uploadedPhoto, true);
      expect(patchedBody, isNotNull);
      expect(
        patchedBody!['photoUrl'],
        'https://api.tolii.in/uploads/profiles/avatar_101.jpg',
      );
      expect(patchedBody!['interests'], ['boxCricket', 'cafeHangout']);
      expect(
        auth.state.avatarUrl,
        'https://api.tolii.in/uploads/profiles/avatar_101.jpg',
      );
      expect(auth.state.profileImagePath, isNull);
      expect(auth.state.selectedInterests, ['Box Cricket', 'Cafe Hangouts']);
    });

    test('3. AuthController.saveProfile fails cleanly if profile photo upload fails (never skips silently)', () async {
      final tempDir = await Directory.systemTemp.createTemp('tolii_mod2_fail_');
      final photoFile = File('${tempDir.path}/bad.jpg');
      await photoFile.writeAsBytes([1, 2, 3, 4]);

      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final storage = MemoryTokenStorage(
        accessToken: 'jwt_access',
        refreshToken: 'jwt_refresh',
        userId: 'u_mysql_1',
      );

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/users/username-available') {
          return http.Response(jsonEncode({'success': true, 'available': true}), 200);
        }
        if (request.url.path == '/api/media/upload') {
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'UPLOAD_ERROR',
              'message': 'File too large for profile photo.',
            }),
            400,
          );
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      final auth = AuthController.instance;
      auth.configureDependencies(
        apiService: AuthApiService(client: client),
        tokenStorage: storage,
        hasActiveJwtSession: true,
        userId: 'u_mysql_1',
      );

      final ok = await auth.saveProfile(
        firstName: 'Kuldip',
        profileImagePath: photoFile.path,
      );

      expect(ok, false);
      expect(auth.state.authError, 'File too large for profile photo.');
    });

    test('4. ProfileApiService, UserRepository & UsernameRepository use REST endpoints & ActivitySummary parses', () async {
      final storage = MemoryTokenStorage(
        accessToken: 'jwt_access',
        refreshToken: 'jwt_refresh',
        userId: 'u_mysql_2',
      );

      bool fitnessSynced = false;
      bool deletedAccount = false;

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/users/username-available') {
          final uname = request.url.queryParameters['username'];
          return http.Response(
            jsonEncode({'success': true, 'available': uname == 'fresh_player'}),
            200,
          );
        }
        if (request.url.path == '/api/users/me' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'user': {
                'id': 'u_mysql_2',
                'firstName': 'Neha',
                'lastName': 'Patel',
                'username': 'nehapatel',
                'photoUrl': 'https://api.tolii.in/uploads/profiles/neha.jpg',
                'selectedCity': 'Ahmedabad',
                'interests': ['badminton'],
                'isProfileComplete': true,
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/users/me' && request.method == 'PATCH') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'user': {
                'id': 'u_mysql_2',
                'firstName': body['firstName'] ?? 'Neha',
                'username': body['username'] ?? 'nehapatel',
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/users/me' && request.method == 'DELETE') {
          deletedAccount = true;
          return http.Response(
            jsonEncode({'success': true, 'message': 'Account deleted.'}),
            200,
          );
        }
        if (request.url.path == '/api/users/me/activity-summary') {
          return http.Response(
            jsonEncode({
              'success': true,
              'activeLevel': 'Rising',
              'progressFactor': 0.62,
              'gamesPlayedCount': 3,
              'gamesHostedCount': 1,
              'bookingsCount': 2,
              'recentFeed': [
                {
                  'id': 'feed_1',
                  'title': 'Booked Turf Arena',
                  'timeAgoLabel': '2h ago',
                  'category': 'booking',
                  'iconKey': 'turf',
                  'createdAtMs': 1797000000000,
                },
                {
                  'id': 'feed_2',
                  'title': 'Joined Box Cricket match',
                  'timeAgoLabel': 'Yesterday',
                  'category': 'activity',
                  'iconKey': 'box_cricket',
                  'createdAtMs': 1796900000000,
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/users/me/fitness-sync') {
          fitnessSynced = true;
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      final profileApi = ProfileApiService(client: client);
      final userRepo = UserRepository(apiService: profileApi);
      final usernameRepo = UsernameRepository(apiService: profileApi);
      final profileCtrl = ProfileController.instance;
      profileCtrl.configureForTest(apiService: profileApi);

      expect(await usernameRepo.isUsernameAvailableRemote('fresh_player'), true);
      expect(await usernameRepo.isUsernameAvailableRemote('taken_player'), false);

      final loadedUser = await userRepo.getUserProfile('u_mysql_2');
      expect(loadedUser, isNotNull);
      expect(loadedUser!.photoUrl, 'https://api.tolii.in/uploads/profiles/neha.jpg');

      final savedRepo = await userRepo.saveUserProfile(
        UserProfileModel(
          uid: 'u_mysql_2',
          firstName: 'Neha',
          lastName: 'Patel',
          username: 'nehapatel',
          normalizedUsername: 'nehapatel',
          interests: const ['Badminton'],
          isProfileComplete: true,
        ),
      );
      expect(savedRepo, true);

      await profileCtrl.syncTodayFitness(steps: 4200, calories: 180, distanceKm: 3.1);
      expect(fitnessSynced, true);

      await profileCtrl.loadActivitySummary();
      expect(profileCtrl.summary.activeLevel, 'Rising');
      expect(profileCtrl.summary.progressFactor, 0.62);
      expect(profileCtrl.summary.gamesPlayedCount, 3);
      expect(profileCtrl.summary.gamesHostedCount, 1);
      expect(profileCtrl.summary.bookingsCount, 2);
      expect(profileCtrl.summary.recentFeed.length, 2);
      expect(profileCtrl.summary.recentFeed.first.title, 'Booked Turf Arena');

      expect(await userRepo.deleteUserAccountData(uid: 'u_mysql_2'), true);
      expect(deletedAccount, true);
    });

    testWidgets('5. ProfileScreen renders dynamic Active Level & Recent Activity from ProfileController', (tester) async {
      final storage = MemoryTokenStorage(
        accessToken: 'jwt_access',
        refreshToken: 'jwt_refresh',
        userId: 'u_widget_1',
      );
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/users/me') {
          return http.Response(
            jsonEncode({
              'success': true,
              'user': {
                'id': 'u_widget_1',
                'firstName': 'Kuldip',
                'lastName': 'Sinh',
                'username': 'kuldipsinh',
                'selectedCity': 'Bhavnagar',
                'isProfileComplete': true,
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/users/me/activity-summary') {
          return http.Response(
            jsonEncode({
              'success': true,
              'activeLevel': 'Rising',
              'progressFactor': 0.7,
              'gamesPlayedCount': 4,
              'gamesHostedCount': 2,
              'bookingsCount': 1,
              'recentFeed': [
                {
                  'id': 'f_1',
                  'title': 'Booked Turf Arena',
                  'timeAgoLabel': '2h ago',
                  'category': 'booking',
                  'iconKey': 'turf',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/catalog/sports') {
          return http.Response(jsonEncode({'success': true, 'sports': []}), 200);
        }
        if (request.url.path == '/api/catalog/banners') {
          return http.Response(jsonEncode({'success': true, 'banners': []}), 200);
        }
        if (request.url.path == '/api/config') {
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      AuthController.instance.configureDependencies(
        apiService: AuthApiService(client: client),
        tokenStorage: storage,
        hasActiveJwtSession: true,
        userId: 'u_widget_1',
      );
      ProfileController.instance.configureForTest(
        apiService: ProfileApiService(client: client),
      );
      CatalogController.instance.configureForTest(
        apiService: CatalogApiService(client: client),
      );

      await ProfileController.instance.loadActivitySummary();

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Active Level'), findsOneWidget);
      expect(find.text('4 played • 2 hosted • 1 bookings'), findsOneWidget);
      expect(find.text('Rising'), findsOneWidget);
      expect(find.text('Pro Athlete'), findsOneWidget);
      expect(find.text('Booked Turf Arena'), findsOneWidget);
      expect(find.text('2h ago'), findsOneWidget);
    });

    testWidgets('6. InterestsScreen & HomeScreen render dynamic catalog sports and banners', (tester) async {
      final storage = MemoryTokenStorage();
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/catalog/sports') {
          return http.Response(
            jsonEncode({
              'success': true,
              'exploreCategories': [
                {
                  'id': 'sp_1',
                  'slug': 'boxCricket',
                  'name': 'Box Cricket',
                  'iconKey': 'box_cricket',
                  'bgHex': '#EFF6FF',
                  'isExploreCategory': true,
                },
              ],
              'venueSports': [],
              'interestOptions': [
                {'id': 'sp_1', 'slug': 'boxCricket', 'name': 'Box Cricket', 'iconKey': 'box_cricket'},
                {'id': 'sp_2', 'slug': 'padelTennis', 'name': 'Padel Tennis', 'iconKey': 'tennis'},
              ],
              'sports': [
                {'id': 'sp_1', 'slug': 'boxCricket', 'name': 'Box Cricket', 'iconKey': 'box_cricket'},
                {'id': 'sp_2', 'slug': 'padelTennis', 'name': 'Padel Tennis', 'iconKey': 'tennis'},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/catalog/banners') {
          return http.Response(
            jsonEncode({
              'success': true,
              'banners': [
                {
                  'id': 'b_live',
                  'badge': 'LIVE CATALOG',
                  'title': 'Play With Your Squad',
                  'subtitle': 'Backed by MySQL catalog API',
                  'gradientStartHex': '#063E9E',
                  'gradientEndHex': '#0284C7',
                  'imageKey': 'banner_explore',
                  'ctaRoute': 'tab:explore',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/config') {
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      CatalogController.instance.configureForTest(
        apiService: CatalogApiService(client: client),
      );
      await CatalogController.instance.loadCatalog(forceRefresh: true);

      await tester.pumpWidget(
        MaterialApp(
          home: InterestsScreen(authController: AuthController.instance),
        ),
      );
      await tester.pump();
      expect(find.text('Padel Tennis'), findsOneWidget);
      expect(find.text('Box Cricket'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pump();
      expect(find.text('Play With Your Squad'), findsWidgets);
      expect(find.text('LIVE CATALOG'), findsWidgets);
      expect(find.text('Backed by MySQL catalog API'), findsWidgets);
    });
  });
}
