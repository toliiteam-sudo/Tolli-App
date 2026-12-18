import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/network/api_exception.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/modules/auth/controllers/auth_controller.dart';
import 'package:tolii/modules/auth/services/auth_api_service.dart';
import 'package:tolii/modules/auth/views/otp_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Module 1: ApiClient, SecureTokenStorage & Auth Flow Tests', () {
    test('1. ApiClient intercepts 401 TOKEN_EXPIRED with single-flight refresh and retries once', () async {
      int meCalls = 0;
      int refreshCalls = 0;
      final storage = MemoryTokenStorage(
        accessToken: 'expired_access',
        refreshToken: 'valid_refresh_1',
        userId: 'user_mysql_1',
      );

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/users/me') {
          meCalls++;
          final authHeader = request.headers['Authorization'];
          if (authHeader == 'Bearer expired_access') {
            return http.Response(
              jsonEncode({
                'success': false,
                'code': 'TOKEN_EXPIRED',
                'message': 'Access token expired',
              }),
              401,
            );
          }
          if (authHeader == 'Bearer fresh_access_2') {
            return http.Response(
              jsonEncode({
                'success': true,
                'user': {
                  'id': 'user_mysql_1',
                  'firstName': 'Kuldip',
                  'lastName': 'Sinh',
                  'username': 'kuldip',
                  'isProfileComplete': true,
                },
              }),
              200,
            );
          }
        }

        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refreshToken'], 'valid_refresh_1');
          return http.Response(
            jsonEncode({
              'success': true,
              'accessToken': 'fresh_access_2',
              'refreshToken': 'valid_refresh_2',
              'user': {'id': 'user_mysql_1'},
            }),
            200,
          );
        }

        return http.Response('Not found', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );

      // Fire two concurrent authenticated calls while access token is expired
      final results = await Future.wait([
        client.get('/api/users/me'),
        client.get('/api/users/me'),
      ]);

      expect(refreshCalls, 1); // Single-flight refresh lock
      expect(meCalls, 4); // 2 initial 401s + 2 retries
      expect(results[0]['user']['username'], 'kuldip');
      expect(await storage.getAccessToken(), 'fresh_access_2');
      expect(await storage.getRefreshToken(), 'valid_refresh_2');
    });

    test('2. WhatsApp OTP request & verify stores JWT tokens and populates AuthController state', () async {
      final storage = MemoryTokenStorage();
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/auth/whatsapp/request-otp') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['phone'], '7984551150');
          return http.Response(
            jsonEncode({'success': true, 'message': 'OTP sent via WhatsApp'}),
            200,
          );
        }
        if (request.url.path == '/api/auth/whatsapp/verify-otp') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['phone'], '7984551150');
          expect(body['otp'], '654321');
          return http.Response(
            jsonEncode({
              'success': true,
              'accessToken': 'jwt_access_wa',
              'refreshToken': 'jwt_refresh_wa',
              'isNewUser': true,
              'user': {
                'id': 'u_wa_101',
                'phoneNumber': '+917984551150',
                'authProvider': 'whatsapp_otp',
                'isProfileComplete': false,
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/auth/logout') {
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response(
          jsonEncode({'success': false, 'code': 'NOT_FOUND', 'message': 'No route'}),
          404,
        );
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      final api = AuthApiService(client: client);
      final auth = AuthController.instance;
      auth.configureDependencies(apiService: api, tokenStorage: storage);

      auth.setAuthMode('phone');
      expect(auth.validatePhone('7984551150'), true);
      expect(await auth.sendOtp(), true);
      expect(auth.state.currentStep, 2);

      auth.updateOtp('654321');
      expect(await auth.verifyOtp(), true);

      expect(auth.isAuthenticated, true);
      expect(auth.currentUserId, 'u_wa_101');
      expect(auth.state.uid, 'u_wa_101');
      expect(auth.state.isProfileComplete, false);
      expect(auth.state.currentStep, 3);
      expect(await storage.getAccessToken(), 'jwt_access_wa');
      expect(await storage.getRefreshToken(), 'jwt_refresh_wa');

      await auth.signOut();
      expect(auth.isAuthenticated, false);
      expect(auth.currentUserId, isNull);
      expect(await storage.hasSession(), false);
    });

    test('3. Google ID token exchange & Email OTP surface backend envelope errors cleanly', () async {
      final storage = MemoryTokenStorage();
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/auth/google') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['idToken'], 'fb_google_id_token_xyz');
          return http.Response(
            jsonEncode({
              'success': true,
              'accessToken': 'jwt_google_access',
              'refreshToken': 'jwt_google_refresh',
              'isNewUser': false,
              'user': {
                'id': 'u_google_9',
                'email': 'player@gmail.com',
                'firstName': 'Aarav',
                'lastName': 'Shah',
                'username': 'aarav.shah',
                'authProvider': 'google',
                'isProfileComplete': true,
                'interests': [
                  {'id': 'sp_1', 'slug': 'boxCricket', 'name': 'Box Cricket', 'iconKey': 'cricket'},
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/auth/request-otp') {
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'OTP_COOLDOWN',
              'message': 'Please wait 60 seconds before requesting another OTP.',
            }),
            429,
          );
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      final api = AuthApiService(client: client);

      final session = await api.authenticateWithGoogleIdToken('fb_google_id_token_xyz');
      expect(session.user.id, 'u_google_9');
      expect(session.user.username, 'aarav.shah');
      expect(session.user.isProfileComplete, true);
      expect(session.user.interests, ['Box Cricket']);
      expect(await storage.getAccessToken(), 'jwt_google_access');

      await expectLater(
        () => api.requestEmailOtp('player@gmail.com'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'OTP_COOLDOWN')
              .having((e) => e.statusCode, 'statusCode', 429),
        ),
      );
    });

    testWidgets('4. OtpScreen auto-verifies as soon as all 6 digits are entered without pressing Verify', (tester) async {
      int verifyCalls = 0;
      final storage = MemoryTokenStorage();
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/auth/whatsapp/verify-otp') {
          verifyCalls++;
          return http.Response(
            jsonEncode({
              'success': true,
              'accessToken': 'jwt_auto_access',
              'refreshToken': 'jwt_auto_refresh',
              'isNewUser': false,
              'user': {
                'id': 'u_auto_1',
                'phoneNumber': '+917984551150',
                'isProfileComplete': false,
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
      );
      auth.setAuthMode('phone');
      auth.validatePhone('7984551150');

      await tester.pumpWidget(
        MaterialApp(
          home: OtpScreen(authController: auth),
        ),
      );

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(6));

      const digits = ['1', '2', '3', '4', '5', '6'];
      for (int i = 0; i < 6; i++) {
        await tester.enterText(fields.at(i), digits[i]);
      }
      await tester.pumpAndSettle();

      expect(verifyCalls, 1);
      expect(auth.isAuthenticated, true);
      expect(auth.currentUserId, 'u_auto_1');
    });
  });
}
