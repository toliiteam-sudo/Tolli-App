import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/controllers/auth_controller.dart';
import 'package:tolii/models/user_profile_model.dart';
import 'package:tolii/views/email_screen.dart';
import 'package:tolii/views/welcome_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TOLII Authentication & User Profile Tests', () {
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

    test('2. Phone validation rejects empty or short numbers and normalizes +91 10-digit input', () {
      final auth = AuthController.instance;

      expect(auth.validatePhone(''), false);
      expect(auth.state.phoneError, isNotNull);

      expect(auth.validatePhone('98765'), false);
      expect(auth.state.phoneError, isNotNull);

      expect(auth.validatePhone('7984551150'), true);
      expect(auth.state.phoneError, isNull);
      expect(auth.state.rawPhoneNumber, '7984551150');
      expect(auth.state.phoneNumber, '+91 7984551150');

      expect(auth.validatePhone('+91 7984551150'), true);
      expect(auth.state.rawPhoneNumber, '7984551150');
    });

    test('3. Incomplete OTP (<6 digits) fails before hitting backend', () async {
      final auth = AuthController.instance;
      auth.setAuthMode('phone');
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

    testWidgets('5. WelcomeScreen & LoginScreen render WhatsApp Phone default, Email toggle, and Google UI', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));
      await tester.pump();
      expect(find.text('Ready. Set. Go'), findsOneWidget);

      final auth = AuthController.instance;
      auth.setAuthMode('phone');
      await tester.pumpWidget(MaterialApp(home: EmailScreen(authController: auth)));
      await tester.pump();

      expect(find.text("You're Almost There!"), findsOneWidget);
      expect(find.text('Enter WhatsApp Number'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Send OTP'), findsOneWidget);

      await tester.tap(find.text('Email'));
      await tester.pump();
      expect(find.text('Enter Email Address'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
