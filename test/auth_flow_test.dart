import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/controllers/auth_controller.dart';
import 'package:tolii/models/user_profile_model.dart';
import 'package:tolii/services/otp_service.dart';
import 'package:tolii/views/email_screen.dart';
import 'package:tolii/views/welcome_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TOLII Authentication & User Profile Database Tests', () {
    test('1. Email validation supports + tags and >4 char TLDs while rejecting invalid emails', () {
      final auth = AuthController.instance;

      expect(AuthController.isValidEmailFormat('user@gmail.com'), true);
      expect(AuthController.isValidEmailFormat('vatsal+tolii@gmail.com'), true);
      expect(AuthController.isValidEmailFormat('coach@academy.sports'), true);
      expect(AuthController.isValidEmailFormat('manager@arena.online'), true);

      expect(auth.validateEmail('player+1@club.technology'), true);
      expect(auth.state.emailError, isNull);

      expect(auth.validateEmail(''), false);
      expect(auth.state.emailError, 'Please enter your email address');

      expect(auth.validateEmail('invalid-email@'), false);
      expect(auth.state.emailError, 'Please enter a valid email address');
    });

    test('2. Phone validation rejects empty or short numbers cleanly', () {
      final auth = AuthController.instance;

      expect(auth.validatePhone(''), false);
      expect(auth.state.phoneError, isNotNull);

      expect(auth.validatePhone('98765'), false);
      expect(auth.state.phoneError, isNotNull);

      expect(auth.validatePhone('9876543210'), true);
      expect(auth.state.phoneError, isNull);
    });

    test('3. Incomplete OTP (<6 digits) fails before hitting backend', () async {
      final auth = AuthController.instance;
      auth.setAuthMode('email');
      auth.updateOtp('123');
      final ok = await auth.verifyOtp();
      expect(ok, false);
      expect(auth.state.otpError, 'Please enter complete 6-digit OTP');
    });

    test('4. UserProfileModel preserves all location, authProvider & identity fields cleanly', () {
      final now = DateTime.now();
      final profile = UserProfileModel(
        uid: 'uid_auth_1',
        firstName: 'Aarav',
        lastName: 'Patel',
        username: 'aaravpatel',
        email: 'aarav+test@tolii.sports',
        phoneNumber: '+91 9876543210',
        photoUrl: 'https://example.com/avatar.jpg',
        selectedCity: 'Bhavnagar',
        selectedState: 'Gujarat',
        areaLocality: 'Sidsar Road',
        streetAddress: 'Near Engineering College',
        pincode: '364002',
        landmark: 'Main Gate',
        locationSummary: 'Sidsar Road, Bhavnagar',
        latitude: 21.7235,
        longitude: 72.1319,
        gender: 'Male',
        interests: const ['Box Cricket', 'Pickleball'],
        authProvider: 'google',
        isProfileComplete: true,
        createdAt: now,
      );

      final map = profile.toMap();
      expect(map['uid'], 'uid_auth_1');
      expect(map['normalizedUsername'], 'aaravpatel');
      expect(map['selectedCity'], 'Bhavnagar');
      expect(map['selectedState'], 'Gujarat');
      expect(map['areaLocality'], 'Sidsar Road');
      expect(map['pincode'], '364002');
      expect(map['latitude'], 21.7235);
      expect(map['longitude'], 72.1319);
      expect(map['authProvider'], 'google');
      expect(map['isProfileComplete'], true);

      final restored = UserProfileModel.fromMap(map, 'uid_auth_1');
      expect(restored.displayName, 'Aarav Patel');
      expect(restored.email, 'aarav+test@tolii.sports');
      expect(restored.selectedCity, 'Bhavnagar');
      expect(restored.selectedState, 'Gujarat');
      expect(restored.pincode, '364002');
      expect(restored.latitude, 21.7235);
      expect(restored.authProvider, 'google');
      expect(restored.interests, ['Box Cricket', 'Pickleball']);
    });

    testWidgets('5. WelcomeScreen & EmailScreen render cleanly with accurate Email/Google UI', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));
      await tester.pump();
      expect(find.text('Ready. Set. Go'), findsOneWidget);

      await tester.pumpWidget(MaterialApp(home: EmailScreen(authController: AuthController.instance)));
      await tester.pump();

      expect(find.text("You're Almost There!"), findsOneWidget);
      expect(find.text('Enter Email Address'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Send OTP'), findsOneWidget);

      // Switch to Phone tab and check honest notice renders cleanly
      await tester.tap(find.text('Phone'));
      await tester.pump();
      expect(find.text('Enter Mobile Number'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('6. Static direct login helper matches tolli@gmail.com case-insensitively and rejects others', () async {
      expect(AuthController.isStaticDirectLoginEmail('tolli@gmail.com'), true);
      expect(AuthController.isStaticDirectLoginEmail('  TOLLI@GMAIL.COM '), true);
      expect(AuthController.isStaticDirectLoginEmail('tolii@gmail.com'), false);
      expect(AuthController.isStaticDirectLoginEmail('other@gmail.com'), false);

      final auth = AuthController.instance;
      auth.setAuthMode('email');
      auth.validateEmail('someone@gmail.com');
      final denied = await auth.signInWithStaticEmail();
      expect(denied, false);
      expect(auth.state.emailError, contains(AuthController.staticDirectLoginEmail));
    });

    test('7. Static direct login hits staticLogin provider and fails cleanly if backend rejects or returns no token', () async {
      final fakeProvider = _FakeStaticOtpProvider();
      OtpService().setProvider(fakeProvider);
      addTearDown(() => OtpService().setProvider(EmailOtpProvider()));

      final auth = AuthController.instance;
      auth.setAuthMode('email');
      auth.validateEmail('tolli@gmail.com');
      final ok = await auth.signInWithStaticEmail();
      expect(fakeProvider.staticLoginCalls, 1);
      expect(ok, false);
      expect(auth.state.emailError, isNotNull);
    });

    testWidgets('8. EmailScreen switches CTA to Continue when tolli@gmail.com is entered', (tester) async {
      final auth = AuthController.instance;
      auth.validateEmail('');
      await tester.pumpWidget(MaterialApp(home: EmailScreen(authController: auth)));
      await tester.pump();

      expect(find.text('Send OTP'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'tolli@gmail.com');
      await tester.pump();

      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Send OTP'), findsNothing);
    });
  });
}

class _FakeStaticOtpProvider extends BaseOtpProvider {
  int staticLoginCalls = 0;

  @override
  Future<void> warmUp() async {}

  @override
  Future<OtpResponse> requestOtp(String target) async =>
      OtpResponse(success: false, message: 'Unexpected OTP request');

  @override
  Future<OtpResponse> verifyOtp(String target, String otp) async =>
      OtpResponse(success: false, message: 'Unexpected OTP verify');

  @override
  Future<OtpResponse> staticLogin(String target) async {
    staticLoginCalls++;
    return OtpResponse(success: true, message: 'ok', firebaseToken: '');
  }
}
