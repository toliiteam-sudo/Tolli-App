import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/auth_model.dart';
import '../models/user_profile_model.dart';
import '../repositories/user_repository.dart';
import '../repositories/username_repository.dart';
import '../services/otp_service.dart';
import '../utils/username_validator.dart';

class AuthController extends ChangeNotifier {
  static final AuthController _instance = AuthController._internal();
  factory AuthController() => _instance;
  static AuthController get instance => _instance;

  final UserRepository _userRepository = UserRepository();
  final UsernameRepository _usernameRepository = UsernameRepository();

  final AuthModel _state = AuthModel();
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;
  bool get isFirebaseAuthenticated {
    try {
      return FirebaseAuth.instance.currentUser != null;
    } catch (e) {
      return false;
    }
  }

  Timer? _timer;
  int _resendCountdown = 23;
  bool _canResend = false;

  AuthModel get state => _state;
  int get resendCountdown => _resendCountdown;
  bool get canResend => _canResend;
  String get formattedCountdown {
    final minutes = (_resendCountdown ~/ 60).toString().padLeft(2, '0');
    final seconds = (_resendCountdown % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// Read-only preview username generated dynamically from First Name + Last Name
  String get previewUsername => UsernameValidator.generateBaseUsername(_state.firstName, _state.lastName);

  // Step Navigation
  void setStep(int step) {
    if (step >= 1 && step <= 5) {
      _state.currentStep = step;
      notifyListeners();
    }
  }

  // Auth Mode (phone vs email)
  void setAuthMode(String mode) {
    _state.authMode = mode;
    _state.phoneError = null;
    _state.emailError = null;
    notifyListeners();
  }

  static const String staticDirectLoginEmail = 'tolli@gmail.com';

  static bool isStaticDirectLoginEmail(String email) =>
      email.trim().toLowerCase() == staticDirectLoginEmail;

  /// Practical email validation supporting + aliases and long modern TLDs (.online, .sports, etc.)
  static final RegExp _emailRegex = RegExp(
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$",
  );

  static bool isValidEmailFormat(String email) => _emailRegex.hasMatch(email.trim());

  // Email Validation
  bool validateEmail(String email) {
    final trimmed = email.trim();
    _state.email = trimmed;

    if (trimmed.isEmpty) {
      _state.emailError = 'Please enter your email address';
      notifyListeners();
      return false;
    }

    if (!_emailRegex.hasMatch(trimmed)) {
      _state.emailError = 'Please enter a valid email address';
      notifyListeners();
      return false;
    }

    _state.emailError = null;
    notifyListeners();
    return true;
  }

  void clearEmailError() {
    if (_state.emailError != null) {
      _state.emailError = null;
      notifyListeners();
    }
  }

  // Phone Validation
  bool validatePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    _state.rawPhoneNumber = phone;
    _state.phoneNumber = '+91 $phone'.trim();

    if (digits.isEmpty) {
      _state.phoneError = 'Please enter your mobile number';
      notifyListeners();
      return false;
    }

    if (digits.length < 10) {
      _state.phoneError = 'Please enter a valid 10-digit mobile number';
      notifyListeners();
      return false;
    }

    _state.phoneError = null;
    notifyListeners();
    return true;
  }

  void clearPhoneError() {
    if (_state.phoneError != null) {
      _state.phoneError = null;
      notifyListeners();
    }
  }

  void toggleWhatsappOptIn() {
    _state.isWhatsappOptedIn = !_state.isWhatsappOptedIn;
    notifyListeners();
  }

  Timer? _usernameDebounceTimer;
  int _usernameRequestId = 0;

  // Send OTP (Step 1 -> Step 2)
  Future<bool> sendOtp() async {
    _state.isLoading = true;
    _state.emailError = null;
    _state.phoneError = null;
    notifyListeners();

    try {
      if (_state.authMode == 'email') {
        if (_state.email.trim().isEmpty) {
          _state.isLoading = false;
          _state.emailError = 'Please enter your email address';
          notifyListeners();
          return false;
        }

        final response = await OtpService().requestOtp(_state.email.trim());
        _state.isLoading = false;

        if (!response.success) {
          _state.emailError = response.message;
          notifyListeners();
          return false;
        }

        _state.otpError = null;
        startResendTimer(seconds: 60);
        _state.currentStep = 2;
        notifyListeners();
        return true;
      } else {
        _state.isLoading = false;
        _state.phoneError = 'SMS OTP is temporarily unavailable. Please sign in using Email OTP or Google Sign-In.';
        notifyListeners();
        return false;
      }
    } catch (e) {
      debugPrint('[AuthController] sendOtp exception: $e');
      _state.emailError = 'An unexpected error occurred. Please try again.';
      return false;
    } finally {
      _state.isLoading = false;
      notifyListeners();
    }
  }

  void startResendTimer({int seconds = 23}) {
    _timer?.cancel();
    _resendCountdown = seconds;
    _canResend = false;
    notifyListeners();

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCountdown > 1) {
        _resendCountdown--;
        notifyListeners();
      } else {
        _resendCountdown = 0;
        _canResend = true;
        _timer?.cancel();
        notifyListeners();
      }
    });
  }

  void updateOtp(String otp) {
    _state.otp = otp;
    if (_state.otpError != null) {
      _state.otpError = null;
    }
    notifyListeners();
  }

  // Verify OTP (Step 2 -> Step 3)
  Future<bool> verifyOtp() async {
    if (_state.otp.isEmpty || _state.otp.length < 6) {
      _state.otpError = 'Please enter complete 6-digit OTP';
      notifyListeners();
      return false;
    }

    _state.isLoading = true;
    _state.otpError = null;
    notifyListeners();

    try {
      if (_state.authMode == 'email') {
        final response = await OtpService().verifyOtp(
          _state.email.trim(),
          _state.otp.trim(),
        );

        if (!response.success) {
          _state.isLoading = false;
          _state.otpError = response.message;
          notifyListeners();
          return false;
        }

        if (response.firebaseToken == null || response.firebaseToken!.isEmpty) {
          _state.isLoading = false;
          _state.otpError = 'Authentication session could not be verified by server. Please try again.';
          notifyListeners();
          return false;
        }

        final sessionError = await _establishCustomTokenSession(
          firebaseToken: response.firebaseToken!,
          targetEmail: _state.email.trim().toLowerCase(),
          authProvider: 'email_otp',
          preserveEmailOnNewSession: true,
        );
        if (sessionError != null) {
          _state.isLoading = false;
          _state.otpError = sessionError;
          notifyListeners();
          return false;
        }

        _state.isLoading = false;
        _state.otpError = null;
        if (!_state.isProfileComplete) {
          _state.currentStep = 3;
        }
        notifyListeners();
        return true;
      } else {
        _state.isLoading = false;
        _state.otpError = 'SMS verification is unsupported without an active phone auth session. Please use Email OTP.';
        notifyListeners();
        return false;
      }
    } catch (e) {
      debugPrint('[AuthController] verifyOtp exception: $e');
      _state.otpError = 'Verification failed. Please try again.';
      return false;
    } finally {
      _state.isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> _establishCustomTokenSession({
    required String firebaseToken,
    required String targetEmail,
    required String authProvider,
    bool preserveEmailOnNewSession = true,
    bool seedStaticProfileIfMissing = false,
  }) async {
    try {
      final existingUser = _auth.currentUser;
      if (existingUser != null && (existingUser.email ?? '').trim().toLowerCase() != targetEmail) {
        await _auth.signOut();
        try {
          await _googleSignIn.signOut();
        } catch (_) {}
      }

      final userCredential = await _auth.signInWithCustomToken(firebaseToken);
      final user = userCredential.user;
      if (user == null) {
        return 'Failed to establish user session. Please try again.';
      }

      _state.authProvider = authProvider;
      _state.isGoogleSignedIn = false;

      final remoteProfile = await _userRepository.getUserProfile(user.uid);
      if (remoteProfile != null) {
        await _applyRemoteProfile(remoteProfile, user);
      } else {
        _resetProfileFieldsForNewSession(preserveEmail: preserveEmailOnNewSession);
        if (seedStaticProfileIfMissing) {
          _state.email = targetEmail;
          await saveProfile(
            firstName: 'Tolii',
            lastName: 'Player',
            email: targetEmail,
            location: 'Bhavnagar',
            interestedActivities: const ['Box Cricket', 'Badminton'],
          );
        }
      }
      return null;
    } catch (authError) {
      debugPrint('[AUTH] Firebase signInWithCustomToken error: $authError');
      return 'Sign-in failed. Please try again.';
    }
  }

  /// Direct sign-in without OTP for the designated static email (`tolli@gmail.com`).
  Future<bool> signInWithStaticEmail() async {
    final cleanEmail = _state.email.trim().toLowerCase();
    if (!isStaticDirectLoginEmail(cleanEmail)) {
      _state.emailError = 'Direct login without OTP is only available for $staticDirectLoginEmail';
      notifyListeners();
      return false;
    }

    _state.isLoading = true;
    _state.emailError = null;
    _state.authError = null;
    notifyListeners();

    try {
      final response = await OtpService().staticLogin(cleanEmail);
      if (!response.success) {
        _state.emailError = response.message;
        return false;
      }

      if (response.firebaseToken == null || response.firebaseToken!.isEmpty) {
        _state.emailError = 'Authentication session could not be verified by server. Please try again.';
        return false;
      }

      final sessionError = await _establishCustomTokenSession(
        firebaseToken: response.firebaseToken!,
        targetEmail: cleanEmail,
        authProvider: 'static_email',
        preserveEmailOnNewSession: true,
        seedStaticProfileIfMissing: true,
      );
      if (sessionError != null) {
        _state.emailError = sessionError;
        return false;
      }

      _state.otpError = null;
      if (!_state.isProfileComplete) {
        _state.currentStep = 3;
      }
      return true;
    } catch (e) {
      debugPrint('[AuthController] signInWithStaticEmail exception: $e');
      _state.emailError = 'Direct login failed. Please try again.';
      return false;
    } finally {
      _state.isLoading = false;
      notifyListeners();
    }
  }

  Future<void> resendOtp() async {
    if (!_canResend) return;

    _state.otp = '';
    _state.otpError = null;
    _state.isLoading = true;
    notifyListeners();

    try {
      if (_state.authMode == 'email') {
        final response = await OtpService().requestOtp(_state.email.trim());
        _state.isLoading = false;

        if (!response.success) {
          _state.otpError = response.message;
          notifyListeners();
          return;
        }

        startResendTimer(seconds: 60);
        notifyListeners();
      } else {
        await Future.delayed(const Duration(milliseconds: 500));
        _state.isLoading = false;
        startResendTimer(seconds: 23);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[AuthController] resendOtp exception: $e');
      _state.otpError = 'Failed to resend code. Please try again.';
    } finally {
      _state.isLoading = false;
      notifyListeners();
    }
  }

  // Step 3: Location Management
  void detectLocation() {
    _state.isLocationDetected = true;
    _state.pincodeError = null;
    notifyListeners();
  }

  void setMapSelectedLocation({
    required double latitude,
    required double longitude,
    required String address,
    String? street,
    String? area,
    String? city,
    String? state,
    String? pincode,
  }) {
    _state.latitude = latitude;
    _state.longitude = longitude;
    if (city != null && city.isNotEmpty) {
      _state.selectedCity = city;
    }
    if (state != null && state.isNotEmpty) {
      _state.selectedState = state;
    }
    if (street != null && street.isNotEmpty) {
      _state.streetAddress = street;
    }
    if (area != null && area.isNotEmpty) {
      _state.areaLocality = area;
    } else if (address.isNotEmpty) {
      _state.areaLocality = address.split(',').first.trim();
    }
    if (pincode != null && pincode.isNotEmpty) {
      _state.pincode = pincode;
    }
    _state.locationSummary = address.isNotEmpty ? address : (_state.selectedCity.isNotEmpty ? _state.selectedCity : 'Location Set');
    _state.isLocationDetected = true;
    _state.pincodeError = null;
    notifyListeners();
  }

  void setManualLocation({
    required String state,
    required String city,
    required String locality,
    String street = '',
    required String pincode,
    String landmark = '',
  }) {
    _state.selectedState = state;
    _state.selectedCity = city;
    _state.areaLocality = locality;
    _state.streetAddress = street;
    _state.pincode = pincode;
    _state.landmark = landmark;
    _state.locationSummary = locality.isNotEmpty ? '$locality, $city' : '$city, India';
    _state.isLocationDetected = false;
    notifyListeners();
  }

  bool validatePincode(String pincode) {
    final digits = pincode.replaceAll(RegExp(r'\D'), '');
    _state.pincode = pincode;

    if (digits.length != 6) {
      _state.pincodeError = 'Enter a valid 6-digit pincode';
      notifyListeners();
      return false;
    }

    _state.pincodeError = null;
    notifyListeners();
    return true;
  }

  void clearPincodeError() {
    if (_state.pincodeError != null) {
      _state.pincodeError = null;
      notifyListeners();
    }
  }

  Future<bool> confirmLocation() async {
    _state.isLoading = true;
    notifyListeners();

    await Future.delayed(const Duration(milliseconds: 250));
    _state.isLoading = false;
    _state.currentStep = 4;
    notifyListeners();
    return true;
  }

  // Step 4: Interests Management
  void toggleInterest(String interest) {
    if (_state.selectedInterests.contains(interest)) {
      _state.selectedInterests.remove(interest);
    } else {
      _state.selectedInterests.add(interest);
    }
    notifyListeners();
  }

  bool isInterestSelected(String interest) {
    return _state.selectedInterests.contains(interest);
  }

  Future<bool> continueFromInterests() async {
    _state.currentStep = 5;
    notifyListeners();
    return true;
  }

  // Step 5: Profile Creation
  void updateProfileNames({required String firstName, required String lastName}) {
    _state.firstName = firstName;
    _state.lastName = lastName;
    notifyListeners();
  }

  void updateContactInfo({String? email, String? phone}) {
    if (email != null) _state.email = email.trim();
    if (phone != null) _state.phoneNumber = phone.trim();
    notifyListeners();
  }

  void updateUsername(String username) {
    final norm = UsernameValidator.normalize(username);

    if (norm == _state.username &&
        _state.checkedUsername == norm &&
        _state.usernameValidationStatus == UsernameValidationStatus.available) {
      return;
    }

    _usernameDebounceTimer?.cancel();
    _state.username = norm;
    _state.checkedUsername = null;

    if (norm.isEmpty) {
      _state.usernameValidationStatus = UsernameValidationStatus.idle;
      _state.isUsernameAvailable = false;
      _state.usernameError = null;
      notifyListeners();
      return;
    }

    final formatError = UsernameValidator.getValidationError(norm);
    if (formatError != null) {
      _state.usernameValidationStatus = UsernameValidationStatus.invalid;
      _state.isUsernameAvailable = false;
      _state.usernameError = formatError;
      notifyListeners();
      return;
    }

    _state.usernameValidationStatus = UsernameValidationStatus.checking;
    _state.isUsernameAvailable = false;
    _state.usernameError = null;
    notifyListeners();

    _usernameRequestId++;
    final currentRequestId = _usernameRequestId;

    _usernameDebounceTimer = Timer(const Duration(milliseconds: 350), () async {
      final checkResult = await _usernameRepository.checkUsernameAvailabilityRemote(
        norm,
        currentUid: _auth.currentUser?.uid,
      );

      if (currentRequestId == _usernameRequestId && _state.username == norm) {
        if (checkResult == UsernameCheckResult.error) {
          _state.usernameValidationStatus = UsernameValidationStatus.error;
          _state.isUsernameAvailable = false;
          _state.checkedUsername = null;
          _state.usernameError = 'Unable to check availability. Please try again.';
        } else if (checkResult == UsernameCheckResult.taken) {
          _state.usernameValidationStatus = UsernameValidationStatus.taken;
          _state.isUsernameAvailable = false;
          _state.checkedUsername = norm;
          _state.usernameError = UsernameValidator.isReserved(norm)
              ? 'Username is not available'
              : 'Username is already taken';
        } else {
          _state.usernameValidationStatus = UsernameValidationStatus.available;
          _state.isUsernameAvailable = true;
          _state.checkedUsername = norm;
          _state.usernameError = null;
        }
        notifyListeners();
      }
    });
  }

  List<String> getUsernameSuggestions() {
    final rawName = _state.googleDisplayName ??
        '${_state.firstName} ${_state.lastName}'.trim();
    if (rawName.trim().isEmpty) return [];

    final cleanName = rawName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleanName.isEmpty) return [];

    final parts = cleanName.split(' ');
    final first = parts.first;
    final last = parts.length > 1 ? parts.sublist(1).join('') : '';

    final Set<String> suggestions = {};
    if (last.isNotEmpty) {
      suggestions.add('$first$last');
      suggestions.add('$first.$last');
      suggestions.add('${first}_$last');
      suggestions.add('$first${last}01');
    } else {
      suggestions.add('${first}01');
      suggestions.add('${first}_tolii');
      suggestions.add('real_$first');
    }

    final validFormatRegex = RegExp(r'^[a-z0-9_.]+$');
    return suggestions
        .where((s) => s.length >= 3 && s.length <= 30 && validFormatRegex.hasMatch(s))
        .take(4)
        .toList();
  }

  void updateGender(String? gender) {
    _state.gender = gender;
    notifyListeners();
  }

  static const String _googleWebClientId =
      '993511560623-mhbbgab25khlo2f3cn6dsj9iggitp9pq.apps.googleusercontent.com';

  FirebaseAuth get _auth => FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email', 'profile'],
    serverClientId: _googleWebClientId,
  );

  AuthController._internal() {
    _initAuthListener();
  }

  void _initAuthListener() {
    try {
      _auth.userChanges().listen((User? user) {
        if (user != null) {
          _state.googleEmail = user.email;
          _state.googleDisplayName = user.displayName;
          _state.googlePhotoUrl = user.photoURL;

          if (user.email != null && user.email!.isNotEmpty && _state.email.isEmpty) {
            _state.email = user.email!;
          }
          if (user.displayName != null && user.displayName!.isNotEmpty && _state.firstName.isEmpty) {
            final parts = user.displayName!.trim().split(RegExp(r'\s+'));
            _state.firstName = parts.first;
            if (parts.length > 1) {
              _state.lastName = parts.sublist(1).join(' ');
            }
          }
          if (user.photoURL != null && user.photoURL!.isNotEmpty && (_state.avatarUrl == null || _state.avatarUrl!.isEmpty)) {
            _state.avatarUrl = user.photoURL;
          }
          notifyListeners();
        }
      });
    } catch (e) {
      debugPrint('FirebaseAuth userChanges listener omitted in test environment: $e');
    }
  }

  Future<void> _applyRemoteProfile(UserProfileModel remoteProfile, User user) async {
    _state.firstName = remoteProfile.firstName;
    _state.lastName = remoteProfile.lastName;
    _state.username = remoteProfile.username;
    _state.email = remoteProfile.email.isNotEmpty ? remoteProfile.email : (user.email ?? '');
    _state.phoneNumber = remoteProfile.phoneNumber.isNotEmpty ? remoteProfile.phoneNumber : (user.phoneNumber ?? '');
    _state.rawPhoneNumber = _state.phoneNumber;
    _state.selectedCity = remoteProfile.selectedCity;
    _state.selectedState = remoteProfile.selectedState;
    _state.areaLocality = remoteProfile.areaLocality;
    _state.streetAddress = remoteProfile.streetAddress;
    _state.pincode = remoteProfile.pincode;
    _state.landmark = remoteProfile.landmark;
    _state.locationSummary = remoteProfile.locationSummary.isNotEmpty
        ? remoteProfile.locationSummary
        : (remoteProfile.areaLocality.isNotEmpty
            ? '${remoteProfile.areaLocality}, ${remoteProfile.selectedCity}'
            : remoteProfile.selectedCity);
    _state.latitude = remoteProfile.latitude;
    _state.longitude = remoteProfile.longitude;
    _state.gender = remoteProfile.gender;
    _state.avatarUrl = remoteProfile.photoUrl ?? user.photoURL;
    _state.selectedInterests = List<String>.from(remoteProfile.interests);
    _state.authProvider = remoteProfile.authProvider;
    _state.profileCreatedAt = remoteProfile.createdAt;
    _state.isProfileComplete = remoteProfile.isProfileComplete;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('tolii_is_profile_complete', remoteProfile.isProfileComplete);
      await prefs.setString('tolii_user_first_name', _state.firstName);
      await prefs.setString('tolii_user_last_name', _state.lastName);
      await prefs.setString('tolii_user_username', _state.username);
      await prefs.setString('tolii_user_email', _state.email);
      await prefs.setString('tolii_user_phone', _state.phoneNumber);
      await prefs.setString('tolii_user_city', _state.selectedCity);
      if (_state.gender != null) await prefs.setString('tolii_user_gender', _state.gender!);
    } catch (e) {
      debugPrint('[AuthController] SharedPreferences sync warning: $e');
    }
  }

  void _resetProfileFieldsForNewSession({
    bool preserveEmail = false,
    bool preserveGoogleMeta = false,
  }) {
    final savedEmail = preserveEmail ? _state.email : '';
    final gEmail = preserveGoogleMeta ? _state.googleEmail : null;
    final gName = preserveGoogleMeta ? _state.googleDisplayName : null;
    final gPhoto = preserveGoogleMeta ? _state.googlePhotoUrl : null;

    _state.isProfileComplete = false;
    _state.firstName = '';
    _state.lastName = '';
    _state.username = '';
    _state.checkedUsername = null;
    _state.isUsernameAvailable = false;
    _state.usernameValidationStatus = UsernameValidationStatus.idle;
    _state.usernameError = null;
    _state.email = preserveEmail ? savedEmail : (gEmail ?? '');
    _state.phoneNumber = '';
    _state.rawPhoneNumber = '';
    _state.selectedInterests = [];
    _state.selectedCity = '';
    _state.selectedState = '';
    _state.areaLocality = '';
    _state.streetAddress = '';
    _state.pincode = '';
    _state.landmark = '';
    _state.locationSummary = '';
    _state.isLocationDetected = false;
    _state.latitude = null;
    _state.longitude = null;
    _state.gender = null;
    _state.profileImagePath = null;
    _state.avatarUrl = gPhoto;
    _state.profileCreatedAt = null;
    _state.googleEmail = gEmail;
    _state.googleDisplayName = gName;
    _state.googlePhotoUrl = gPhoto;
  }

  Future<void> init() async {
    try {
      final user = _auth.currentUser;
      if (user != null) {
        _state.googleEmail = user.email;
        _state.googleDisplayName = user.displayName;
        _state.googlePhotoUrl = user.photoURL;

        // 1. Try reading profile from Firestore (Source of Truth)
        final remoteProfile = await _userRepository.getUserProfile(user.uid);
        if (remoteProfile != null) {
          await _applyRemoteProfile(remoteProfile, user);
        } else {
          // New user defaults (zero pre-selected interests)
          _resetProfileFieldsForNewSession(preserveEmail: true, preserveGoogleMeta: true);
          if (user.email != null && user.email!.isNotEmpty && _state.email.isEmpty) {
            _state.email = user.email!;
          }
          if (user.displayName != null && user.displayName!.isNotEmpty && _state.firstName.isEmpty) {
            final parts = user.displayName!.trim().split(RegExp(r'\s+'));
            _state.firstName = parts.first;
            if (parts.length > 1) {
              _state.lastName = parts.sublist(1).join(' ');
            }
          }
          if (user.photoURL != null && user.photoURL!.isNotEmpty) {
            _state.avatarUrl = user.photoURL;
          }
          if (user.phoneNumber != null && user.phoneNumber!.isNotEmpty && _state.phoneNumber.isEmpty) {
            _state.phoneNumber = user.phoneNumber!;
            _state.rawPhoneNumber = user.phoneNumber!;
          }
        }
      }
    } catch (e) {
      debugPrint('Error initializing AuthController: $e');
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<bool> saveProfile({
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? location,
    String? gender,
    String? profileImagePath,
    List<String>? interestedActivities,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      _state.authError = 'No authenticated user found. Please log in again.';
      notifyListeners();
      return false;
    }

    if (firstName != null) _state.firstName = firstName.trim();
    if (lastName != null) _state.lastName = lastName.trim();
    if (email != null) _state.email = email.trim();
    if (phone != null) _state.phoneNumber = phone.trim();
    if (location != null) {
      final locTrim = location.trim();
      _state.locationSummary = locTrim;
      if (locTrim.isNotEmpty) {
        _state.selectedCity = locTrim;
      }
    }
    if (gender != null) _state.gender = gender;
    if (profileImagePath != null) _state.profileImagePath = profileImagePath;
    if (interestedActivities != null) _state.selectedInterests = List.from(interestedActivities);

    if (_state.firstName.isEmpty) {
      _state.usernameError = 'Please enter your first name';
      notifyListeners();
      return false;
    }

    final oldUsername = _state.username;

    // 1. Automatically generate and claim unique username in Firestore transaction
    try {
      final assignedUsername = await _usernameRepository.generateAndClaimUniqueUsername(
        uid: user.uid,
        firstName: _state.firstName,
        lastName: _state.lastName,
        oldUsername: oldUsername.isNotEmpty ? oldUsername : null,
      );
      _state.username = assignedUsername;
      _state.checkedUsername = assignedUsername;
      _state.isUsernameAvailable = true;
      _state.usernameValidationStatus = UsernameValidationStatus.available;
      _state.usernameError = null;
    } catch (e) {
      debugPrint('Error during automatic username generation/claim in Firestore transaction: $e');
      _state.usernameError = 'Unable to save profile. Please check network/permissions and try again.';
      _state.isLoading = false;
      notifyListeners();
      return false;
    }

    // 2. Upload local profile photo to Firebase Storage if newly selected so it syncs across devices
    if (_state.profileImagePath != null && _state.profileImagePath!.isNotEmpty) {
      final uploadedUrl = await _userRepository.uploadProfilePhoto(
        uid: user.uid,
        filePath: _state.profileImagePath!,
      );
      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        _state.avatarUrl = uploadedUrl;
      }
    }

    _state.isProfileComplete = true;

    // 3. Save complete user profile to Firestore users/{uid}
    final userProfile = UserProfileModel(
      uid: user.uid,
      firstName: _state.firstName,
      lastName: _state.lastName,
      username: _state.username,
      normalizedUsername: _state.username.trim().toLowerCase(),
      email: _state.email,
      phoneNumber: _state.phoneNumber,
      photoUrl: _state.avatarUrl ?? user.photoURL,
      selectedCity: _state.selectedCity,
      selectedState: _state.selectedState,
      areaLocality: _state.areaLocality,
      streetAddress: _state.streetAddress,
      pincode: _state.pincode,
      landmark: _state.landmark,
      locationSummary: _state.locationSummary,
      latitude: _state.latitude,
      longitude: _state.longitude,
      gender: _state.gender,
      interests: _state.selectedInterests,
      authProvider: _state.authProvider,
      isProfileComplete: true,
      createdAt: _state.profileCreatedAt,
    );

    final savedRemote = await _userRepository.saveUserProfile(userProfile);
    if (!savedRemote) {
      _state.authError = 'Failed to save profile to server. Please check your connection.';
      notifyListeners();
      return false;
    }

    // 4. Sync SharedPreferences local cache
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('tolii_is_profile_complete', true);
      await prefs.setString('tolii_user_first_name', _state.firstName);
      await prefs.setString('tolii_user_last_name', _state.lastName);
      await prefs.setString('tolii_user_username', _state.username);
      await prefs.setString('tolii_user_email', _state.email);
      await prefs.setString('tolii_user_phone', _state.phoneNumber);
      await prefs.setString('tolii_user_city', _state.selectedCity);
      if (_state.gender != null) await prefs.setString('tolii_user_gender', _state.gender!);
      if (_state.profileImagePath != null) await prefs.setString('tolii_user_profile_image', _state.profileImagePath!);
    } catch (e) {
      debugPrint('Error updating SharedPreferences cache: $e');
    }

    notifyListeners();
    return true;
  }

  void updateAvatar(String? avatarUrl) {
    _state.avatarUrl = avatarUrl;
    notifyListeners();
  }

  void updateProfileImagePath(String? path) {
    _state.profileImagePath = path;
    notifyListeners();
  }

  Future<bool> createProfile() async {
    if (_state.firstName.trim().isEmpty) {
      _state.usernameError = 'Please enter your first name';
      notifyListeners();
      return false;
    }

    _state.isLoading = true;
    notifyListeners();

    final success = await saveProfile(
      firstName: _state.firstName,
      lastName: _state.lastName,
      email: _state.email,
      phone: _state.phoneNumber,
      gender: _state.gender,
      profileImagePath: _state.profileImagePath,
    );

    _state.isLoading = false;
    notifyListeners();
    return success;
  }

  void clearAuthError() {
    if (_state.authError != null) {
      _state.authError = null;
      notifyListeners();
    }
  }

  Future<bool> signInWithGoogle() async {
    _state.isGoogleLoading = true;
    _state.authError = null;
    notifyListeners();

    try {
      // Ensure clean account picker instead of silently auto-reusing an old cached account
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      // 1. Open Native Google Account Picker
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        // User cancelled account selection
        _state.isGoogleLoading = false;
        notifyListeners();
        return false;
      }

      // 2. Fetch auth tokens from Google account
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      if ((googleAuth.idToken == null || googleAuth.idToken!.isEmpty) &&
          (googleAuth.accessToken == null || googleAuth.accessToken!.isEmpty)) {
        _state.authError =
            'Google Sign-In did not return a valid token. Please ensure SHA-1 is registered in Firebase Console.';
        _state.isGoogleLoading = false;
        notifyListeners();
        return false;
      }

      // 3. Create Firebase auth credential
      final OAuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // 4. Sign in or link if already signed in with Phone OTP
      final currentUser = _auth.currentUser;
      UserCredential userCredential;
      if (currentUser != null && currentUser.phoneNumber != null && currentUser.phoneNumber!.isNotEmpty) {
        try {
          userCredential = await currentUser.linkWithCredential(credential);
        } on FirebaseAuthException catch (linkEx) {
          if (linkEx.code == 'credential-already-in-use' || linkEx.code == 'provider-already-linked') {
            userCredential = await _auth.signInWithCredential(credential);
          } else {
            rethrow;
          }
        }
      } else {
        userCredential = await _auth.signInWithCredential(credential);
      }

      final User? user = userCredential.user;

      if (user != null) {
        _state.isGoogleSignedIn = true;
        _state.authMode = 'google';
        _state.authProvider = 'google';
        _state.googleEmail = user.email;
        _state.googleDisplayName = user.displayName;
        _state.googlePhotoUrl = user.photoURL;

        // Check Firestore as Source of Truth for existing user profile
        final remoteProfile = await _userRepository.getUserProfile(user.uid);
        if (remoteProfile != null) {
          await _applyRemoteProfile(remoteProfile, user);
        } else {
          // BRAND NEW USER: Zero pre-selected interests & clean location/username
          _resetProfileFieldsForNewSession(preserveGoogleMeta: true);

          if (user.email != null && user.email!.isNotEmpty) {
            _state.email = user.email!;
          }
          if (user.displayName != null && user.displayName!.isNotEmpty) {
            final parts = user.displayName!.trim().split(RegExp(r'\s+'));
            _state.firstName = parts.first;
            if (parts.length > 1) {
              _state.lastName = parts.sublist(1).join(' ');
            }
          }
          if (user.photoURL != null && user.photoURL!.isNotEmpty) {
            _state.avatarUrl = user.photoURL;
          }
        }

        _state.isGoogleLoading = false;
        if (!_state.isProfileComplete) {
          _state.currentStep = 3;
        }
        notifyListeners();
        return true;
      } else {
        _state.authError = 'Failed to retrieve Firebase user details.';
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'account-exists-with-different-credential') {
        _state.authError = 'An account already exists with a different sign-in method.';
      } else if (e.code == 'credential-already-in-use') {
        _state.authError = 'This Google account is already linked to another user.';
      } else if (e.code == 'network-request-failed') {
        _state.authError = 'Network connection error. Please try again.';
      } else {
        _state.authError = e.message ?? 'Authentication failed: ${e.code}';
      }
    } catch (e) {
      final message = e.toString();
      if (message.contains('10') || message.contains('DEVELOPER_ERROR')) {
        _state.authError = 'Google Sign-In configuration issue. Ensure SHA-1 fingerprint is added in Firebase Console.';
      } else if (!message.contains('canceled') && !message.contains('cancelled')) {
        _state.authError = 'Google Sign-In error: $e';
      }
    }

    _state.isGoogleLoading = false;
    notifyListeners();
    return false;
  }

  /// Delete user profile data from Firestore and remove Firebase Auth account safely.
  Future<({bool success, String message})> deleteAccount() async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        return (success: false, message: 'No active user session found.');
      }

      // Check recent login requirement before deleting Firestore documents so we don't orphan Auth
      if (user.providerData.any((p) => p.providerId == 'google.com')) {
        final gUser = await _googleSignIn.signInSilently() ?? await _googleSignIn.signIn();
        if (gUser == null) {
          return (success: false, message: 'Google verification cancelled. Account was not deleted.');
        }
        final gAuth = await gUser.authentication;
        await user.reauthenticateWithCredential(
          GoogleAuthProvider.credential(accessToken: gAuth.accessToken, idToken: gAuth.idToken),
        );
      } else {
        final lastSignIn = user.metadata.lastSignInTime;
        if (lastSignIn != null && DateTime.now().difference(lastSignIn).inMinutes >= 5) {
          return (
            success: false,
            message: 'For your security, please log out and sign back in right before deleting your account.'
          );
        }
      }

      await _userRepository.deleteUserAccountData(
        uid: user.uid,
        username: _state.username,
      );
      await user.delete();
      await signOut();
      return (success: true, message: 'Your TOLII account has been deleted.');
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        return (
          success: false,
          message: 'For security, please log out and sign in again before deleting your account.'
        );
      }
      return (success: false, message: e.message ?? 'Could not delete account.');
    } catch (e) {
      debugPrint('[AuthController] deleteAccount error: $e');
      return (success: false, message: 'Failed to delete account. Please try again.');
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
      await _auth.signOut();
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (e) {
      debugPrint('Error during signOut: $e');
    }
    _state.isGoogleSignedIn = false;
    _state.isGoogleLoading = false;
    _state.authMode = 'email';
    _state.authProvider = 'email_otp';
    _state.authError = null;
    _state.emailError = null;
    _state.phoneError = null;
    _state.otpError = null;
    _state.otp = '';
    _resetProfileFieldsForNewSession();
    _state.currentStep = 1;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _usernameDebounceTimer?.cancel();
    super.dispose();
  }
}
