import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/realtime/socket_service.dart';
import '../../../core/storage/secure_token_storage.dart';
import '../../../repositories/community_repository.dart';
import '../../../services/push_notification_service.dart';
import '../../../utils/username_validator.dart';
import '../../bookings/controllers/bookings_controller.dart';
import '../../catalog/controllers/catalog_controller.dart';
import '../../communities/controllers/communities_controller.dart';
import '../../profile/controllers/profile_controller.dart';
import '../models/auth_model.dart';
import '../models/auth_session_models.dart';
import '../services/auth_api_service.dart';

/// Feature MVC Controller for Authentication, JWT Session Hydration & Onboarding (Module 1).
class AuthController extends ChangeNotifier {
  static final AuthController _instance = AuthController._internal();
  factory AuthController() => _instance;
  static AuthController get instance => _instance;

  static const String _googleWebClientId =
      '993511560623-mhbbgab25khlo2f3cn6dsj9iggitp9pq.apps.googleusercontent.com';

  AuthApiService _apiService;
  TokenStorage _tokenStorage;
  final AuthModel _state = AuthModel();

  bool _isInitialized = false;
  bool _hasActiveJwtSession = false;
  Timer? _timer;
  Timer? _usernameDebounceTimer;
  int _usernameRequestId = 0;
  int _resendCountdown = 60;
  bool _canResend = false;

  AuthController._internal()
      : _apiService = AuthApiService(),
        _tokenStorage = ApiClient.instance.tokenStorage {
    ApiClient.instance.onSessionExpired = _handleRemoteSessionExpired;
    ApiClient.instance.onTokenRefreshed = () {
      unawaited(SocketService.instance.reconnectWithFreshToken());
    };
  }

  @visibleForTesting
  void configureDependencies({
    AuthApiService? apiService,
    TokenStorage? tokenStorage,
    bool? hasActiveJwtSession,
    String? userId,
  }) {
    if (apiService != null) _apiService = apiService;
    if (tokenStorage != null) _tokenStorage = tokenStorage;
    if (hasActiveJwtSession != null) _hasActiveJwtSession = hasActiveJwtSession;
    if (userId != null) _state.userId = userId;
  }

  AuthModel get state => _state;
  bool get isInitialized => _isInitialized;
  bool get isAuthenticated => _hasActiveJwtSession;
  String? get currentUserId => _state.userId;

  /// Compatibility alias for [isAuthenticated] while downstream modules migrate.
  bool get isFirebaseAuthenticated => isAuthenticated;

  int get resendCountdown => _resendCountdown;
  bool get canResend => _canResend;
  String get formattedCountdown {
    final minutes = (_resendCountdown ~/ 60).toString().padLeft(2, '0');
    final seconds = (_resendCountdown % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String get previewUsername =>
      UsernameValidator.generateBaseUsername(_state.firstName, _state.lastName);

  static final RegExp _emailRegex = RegExp(
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$",
  );

  static bool isValidEmailFormat(String email) => _emailRegex.hasMatch(email.trim());

  GoogleSignIn get _googleSignIn => GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: _googleWebClientId,
      );

  void _handleRemoteSessionExpired() {
    _hasActiveJwtSession = false;
    _state.userId = null;
    SocketService.instance.disconnect(clearRooms: true);
    CommunityRepository().clearCache();
    notifyListeners();
  }

  void setStep(int step) {
    if (step >= 1 && step <= 5) {
      _state.currentStep = step;
      notifyListeners();
    }
  }

  void setAuthMode(String mode) {
    _state.authMode = mode;
    _state.phoneError = null;
    _state.emailError = null;
    _state.otpError = null;
    notifyListeners();
  }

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

  bool validatePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    _state.rawPhoneNumber = digits.length > 10 && digits.startsWith('91')
        ? digits.substring(digits.length - 10)
        : digits;
    _state.phoneNumber =
        _state.rawPhoneNumber.isNotEmpty ? '+91 ${_state.rawPhoneNumber}' : '';

    if (digits.isEmpty) {
      _state.phoneError = 'Please enter your WhatsApp mobile number';
      notifyListeners();
      return false;
    }
    if (_state.rawPhoneNumber.length < 10) {
      _state.phoneError = 'Please enter a valid 10-digit mobile number';
      notifyListeners();
      return false;
    }
    _state.phoneError = null;
    notifyListeners();
    return true;
  }

  String _normalizedApiPhone() {
    final digits = _state.rawPhoneNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return digits;
    if (digits.length > 10 && digits.startsWith('91')) {
      return digits.substring(digits.length - 10);
    }
    return digits;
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

  // Step 1 -> Step 2: Request OTP (WhatsApp or Email)
  Future<bool> sendOtp() async {
    _state.isLoading = true;
    _state.emailError = null;
    _state.phoneError = null;
    _state.authError = null;
    notifyListeners();

    try {
      if (_state.authMode == 'phone') {
        final phone = _normalizedApiPhone();
        if (phone.length < 10) {
          _state.phoneError = 'Please enter a valid 10-digit mobile number';
          return false;
        }
        await _apiService.requestWhatsappOtp(phone);
      } else {
        final email = _state.email.trim();
        if (email.isEmpty) {
          _state.emailError = 'Please enter your email address';
          return false;
        }
        await _apiService.requestEmailOtp(email);
      }

      _state.otp = '';
      _state.otpError = null;
      startResendTimer(seconds: 60);
      _state.currentStep = 2;
      return true;
    } on ApiException catch (e) {
      if (_state.authMode == 'phone') {
        _state.phoneError = e.message;
      } else {
        _state.emailError = e.message;
      }
      return false;
    } catch (e) {
      debugPrint('[AuthController] sendOtp error: $e');
      if (_state.authMode == 'phone') {
        _state.phoneError = 'Failed to send WhatsApp OTP. Please try again.';
      } else {
        _state.emailError = 'Failed to send OTP. Please try again.';
      }
      return false;
    } finally {
      _state.isLoading = false;
      notifyListeners();
    }
  }

  void startResendTimer({int seconds = 60}) {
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

  // Step 2 -> Step 3 or Home: Verify OTP
  Future<bool> verifyOtp() async {
    if (_state.otp.trim().length < 6) {
      _state.otpError = 'Please enter complete 6-digit OTP';
      notifyListeners();
      return false;
    }

    _state.isLoading = true;
    _state.otpError = null;
    notifyListeners();

    try {
      final AuthSessionResponse session = _state.authMode == 'phone'
          ? await _apiService.verifyWhatsappOtp(
              phone: _normalizedApiPhone(),
              otp: _state.otp.trim(),
            )
          : await _apiService.verifyEmailOtp(
              email: _state.email.trim(),
              otp: _state.otp.trim(),
            );

      await _applyRemoteUser(session.user);
      _hasActiveJwtSession = true;
      _state.isGoogleSignedIn = false;
      _state.otpError = null;
      unawaited(SocketService.instance.connect());
      if (!_state.isProfileComplete) {
        _state.currentStep = 3;
      }
      return true;
    } on ApiException catch (e) {
      _state.otpError = e.message;
      return false;
    } catch (e) {
      debugPrint('[AuthController] verifyOtp error: $e');
      _state.otpError = 'Verification failed. Please try again.';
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
      if (_state.authMode == 'phone') {
        await _apiService.requestWhatsappOtp(_normalizedApiPhone());
      } else {
        await _apiService.requestEmailOtp(_state.email.trim());
      }
      startResendTimer(seconds: 60);
    } on ApiException catch (e) {
      _state.otpError = e.message;
    } catch (e) {
      debugPrint('[AuthController] resendOtp error: $e');
      _state.otpError = 'Failed to resend code. Please try again.';
    } finally {
      _state.isLoading = false;
      notifyListeners();
    }
  }

  // Google Sign-In via Firebase ID Token -> Backend JWT
  Future<bool> signInWithGoogle() async {
    _state.isGoogleLoading = true;
    _state.authError = null;
    notifyListeners();

    try {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        return false;
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      if ((googleAuth.idToken == null || googleAuth.idToken!.isEmpty) &&
          (googleAuth.accessToken == null || googleAuth.accessToken!.isEmpty)) {
        _state.authError =
            'Google Sign-In did not return a valid token. Ensure SHA-1 is configured.';
        return false;
      }

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
      final fbUser = userCred.user;
      final firebaseIdToken = await fbUser?.getIdToken(true);

      if (fbUser == null || firebaseIdToken == null || firebaseIdToken.isEmpty) {
        _state.authError = 'Could not obtain Google verification token.';
        return false;
      }

      _state.googleEmail = fbUser.email;
      _state.googleDisplayName = fbUser.displayName;
      _state.googlePhotoUrl = fbUser.photoURL;

      final session = await _apiService.authenticateWithGoogleIdToken(firebaseIdToken);
      await _applyRemoteUser(session.user);
      _hasActiveJwtSession = true;
      _state.isGoogleSignedIn = true;
      _state.authMode = 'google';
      _state.authProvider = 'google';
      unawaited(SocketService.instance.connect());

      if (!_state.isProfileComplete) {
        _state.currentStep = 3;
      }
      return true;
    } on ApiException catch (e) {
      _state.authError = e.message;
      return false;
    } on FirebaseAuthException catch (e) {
      _state.authError = e.message ?? 'Google authentication failed (${e.code}).';
      return false;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('10') || msg.contains('DEVELOPER_ERROR')) {
        _state.authError =
            'Google Sign-In configuration error. Ensure SHA-1 is registered.';
      } else if (!msg.contains('canceled') && !msg.contains('cancelled')) {
        _state.authError = 'Google Sign-In error. Please try again.';
      }
      return false;
    } finally {
      _state.isGoogleLoading = false;
      notifyListeners();
    }
  }

  /// Hydrates session on startup from `SecureTokenStorage` and `GET /api/users/me`.
  Future<void> init() async {
    try {
      final hasTokens = await _tokenStorage.hasSession();
      if (hasTokens) {
        final storedUid = await _tokenStorage.getUserId();
        if (storedUid != null && storedUid.isNotEmpty) {
          _state.userId = storedUid;
        }
        try {
          final remoteUser = await _apiService.getMe();
          await _applyRemoteUser(remoteUser);
          _hasActiveJwtSession = true;
          unawaited(SocketService.instance.connect());
        } on ApiException catch (e) {
          if (e.isTokenExpired || e.statusCode == 401 || e.statusCode == 403) {
            await _tokenStorage.clearSession();
            _hasActiveJwtSession = false;
          } else {
            // Preserve session if backend is temporarily unreachable; hydrate from local cache.
            await _hydrateFromPrefsCache();
            _hasActiveJwtSession = _state.userId != null && _state.userId!.isNotEmpty;
          }
        }
      } else {
        // Legacy bridge: if Firebase Google user was signed in prior to migration, exchange ID token once.
        try {
          final fbUser = FirebaseAuth.instance.currentUser;
          if (fbUser != null &&
              fbUser.providerData.any((p) => p.providerId == 'google.com')) {
            final idToken = await fbUser.getIdToken();
            if (idToken != null && idToken.isNotEmpty) {
              final session =
                  await _apiService.authenticateWithGoogleIdToken(idToken);
              await _applyRemoteUser(session.user);
              _hasActiveJwtSession = true;
              unawaited(SocketService.instance.connect());
            }
          }
        } catch (e) {
          debugPrint('[AuthController] Legacy Google migration skipped: $e');
        }
      }
    } catch (e) {
      debugPrint('[AuthController] init error: $e');
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> _applyRemoteUser(AuthUserModel user) async {
    _state.userId = user.id.isNotEmpty ? user.id : _state.userId;
    _state.firstName = user.firstName;
    _state.lastName = user.lastName;
    _state.username = user.username;
    if (user.email.isNotEmpty) _state.email = user.email;
    if (user.phoneNumber.isNotEmpty) {
      _state.phoneNumber = user.phoneNumber;
      _state.rawPhoneNumber = user.phoneNumber.replaceFirst('+91', '').trim();
    }
    _state.selectedCity = user.selectedCity;
    _state.selectedState = user.selectedState;
    _state.areaLocality = user.areaLocality;
    _state.streetAddress = user.streetAddress;
    _state.pincode = user.pincode;
    _state.landmark = user.landmark;
    _state.locationSummary = user.locationSummary.isNotEmpty
        ? user.locationSummary
        : (user.areaLocality.isNotEmpty
            ? '${user.areaLocality}, ${user.selectedCity}'
            : user.selectedCity);
    _state.latitude = user.latitude;
    _state.longitude = user.longitude;
    _state.gender = user.gender;
    if (user.photoUrl != null && user.photoUrl!.isNotEmpty) {
      _state.avatarUrl = user.photoUrl;
      _state.profileImagePath = null;
    } else if (_state.googlePhotoUrl != null && _state.googlePhotoUrl!.isNotEmpty) {
      _state.avatarUrl = _state.googlePhotoUrl;
    }
    _state.selectedInterests = CatalogController.instance.resolveInterestLabels(user.interests);
    _state.authProvider = user.authProvider;
    _state.profileCreatedAt = user.createdAt;
    _state.isProfileComplete = user.isProfileComplete;

    await _syncPrefsCache();
  }

  Future<void> _syncPrefsCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('tolii_is_profile_complete', _state.isProfileComplete);
      await prefs.setString('tolii_user_first_name', _state.firstName);
      await prefs.setString('tolii_user_last_name', _state.lastName);
      await prefs.setString('tolii_user_username', _state.username);
      await prefs.setString('tolii_user_email', _state.email);
      await prefs.setString('tolii_user_phone', _state.phoneNumber);
      await prefs.setString('tolii_user_city', _state.selectedCity);
      if (_state.gender != null) {
        await prefs.setString('tolii_user_gender', _state.gender!);
      }
      if (_state.profileImagePath != null) {
        await prefs.setString('tolii_user_profile_image', _state.profileImagePath!);
      }
    } catch (e) {
      debugPrint('[AuthController] SharedPreferences sync warning: $e');
    }
  }

  Future<void> _hydrateFromPrefsCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _state.isProfileComplete = prefs.getBool('tolii_is_profile_complete') ?? false;
      _state.firstName = prefs.getString('tolii_user_first_name') ?? _state.firstName;
      _state.lastName = prefs.getString('tolii_user_last_name') ?? _state.lastName;
      _state.username = prefs.getString('tolii_user_username') ?? _state.username;
      _state.email = prefs.getString('tolii_user_email') ?? _state.email;
      _state.phoneNumber = prefs.getString('tolii_user_phone') ?? _state.phoneNumber;
      _state.selectedCity = prefs.getString('tolii_user_city') ?? _state.selectedCity;
      _state.gender = prefs.getString('tolii_user_gender') ?? _state.gender;
    } catch (_) {}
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
    if (city != null && city.isNotEmpty) _state.selectedCity = city;
    if (state != null && state.isNotEmpty) _state.selectedState = state;
    if (street != null && street.isNotEmpty) _state.streetAddress = street;
    if (area != null && area.isNotEmpty) {
      _state.areaLocality = area;
    } else if (address.isNotEmpty) {
      _state.areaLocality = address.split(',').first.trim();
    }
    if (pincode != null && pincode.isNotEmpty) _state.pincode = pincode;
    _state.locationSummary = address.isNotEmpty
        ? address
        : (_state.selectedCity.isNotEmpty ? _state.selectedCity : 'Location Set');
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

  bool isInterestSelected(String interest) =>
      _state.selectedInterests.contains(interest);

  Future<bool> continueFromInterests() async {
    _state.currentStep = 5;
    notifyListeners();
    return true;
  }

  // Step 5: Profile Creation & Username Check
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
      try {
        final available = await _apiService.isUsernameAvailable(norm);
        if (currentRequestId != _usernameRequestId || _state.username != norm) {
          return;
        }
        if (available) {
          _state.usernameValidationStatus = UsernameValidationStatus.available;
          _state.isUsernameAvailable = true;
          _state.checkedUsername = norm;
          _state.usernameError = null;
        } else {
          _state.usernameValidationStatus = UsernameValidationStatus.taken;
          _state.isUsernameAvailable = false;
          _state.checkedUsername = norm;
          _state.usernameError = UsernameValidator.isReserved(norm)
              ? 'Username is not available'
              : 'Username is already taken';
        }
      } catch (_) {
        if (currentRequestId != _usernameRequestId || _state.username != norm) {
          return;
        }
        _state.usernameValidationStatus = UsernameValidationStatus.error;
        _state.isUsernameAvailable = false;
        _state.checkedUsername = null;
        _state.usernameError = 'Unable to check availability. Please try again.';
      }
      notifyListeners();
    });
  }

  List<String> getUsernameSuggestions() {
    final rawName =
        _state.googleDisplayName ?? '${_state.firstName} ${_state.lastName}'.trim();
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
      suggestions.addAll(['$first$last', '$first.$last', '${first}_$last', '$first${last}01']);
    } else {
      suggestions.addAll(['${first}01', '${first}_tolii', 'real_$first']);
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

  void updateAvatar(String? avatarUrl) {
    _state.avatarUrl = avatarUrl;
    notifyListeners();
  }

  void updateProfileImagePath(String? path) {
    _state.profileImagePath = path;
    notifyListeners();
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
    if (!isAuthenticated) {
      _state.authError = 'No authenticated session found. Please log in again.';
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
      if (locTrim.isNotEmpty) _state.selectedCity = locTrim;
    }
    if (gender != null) _state.gender = gender;
    if (profileImagePath != null) _state.profileImagePath = profileImagePath;
    if (interestedActivities != null) {
      _state.selectedInterests = List.from(interestedActivities);
    }

    if (_state.firstName.isEmpty) {
      _state.usernameError = 'Please enter your first name';
      notifyListeners();
      return false;
    }

    try {
      if (_state.profileImagePath != null && _state.profileImagePath!.isNotEmpty) {
        try {
          final uploadedUrl = await _apiService.uploadProfilePhoto(_state.profileImagePath!);
          if (uploadedUrl == null || uploadedUrl.isEmpty) {
            _state.authError = 'Failed to upload profile photo. Please try again.';
            notifyListeners();
            return false;
          }
          _state.avatarUrl = uploadedUrl;
          _state.profileImagePath = null;
        } on ApiException catch (e) {
          _state.authError = e.message;
          notifyListeners();
          return false;
        } catch (uploadErr) {
          debugPrint('[AuthController] Profile photo upload error: $uploadErr');
          _state.authError = 'Failed to upload profile photo. Please try again.';
          notifyListeners();
          return false;
        }
      }

      final explicitUsername = _state.username.trim();
      final candidateUsername = explicitUsername.isNotEmpty
          ? explicitUsername
          : UsernameValidator.generateBaseUsername(_state.firstName, _state.lastName);

      final Map<String, dynamic> payload = {
        'firstName': _state.firstName,
        'lastName': _state.lastName,
        'username': candidateUsername,
        if (_state.email.isNotEmpty) 'email': _state.email,
        if (_state.phoneNumber.isNotEmpty) 'phoneNumber': _state.phoneNumber,
        if (_state.avatarUrl != null && _state.avatarUrl!.isNotEmpty)
          'photoUrl': _state.avatarUrl,
        if (_state.selectedCity.isNotEmpty) 'selectedCity': _state.selectedCity,
        if (_state.selectedState.isNotEmpty) 'selectedState': _state.selectedState,
        if (_state.areaLocality.isNotEmpty) 'areaLocality': _state.areaLocality,
        if (_state.streetAddress.isNotEmpty) 'streetAddress': _state.streetAddress,
        if (_state.pincode.isNotEmpty) 'pincode': _state.pincode,
        if (_state.landmark.isNotEmpty) 'landmark': _state.landmark,
        if (_state.locationSummary.isNotEmpty)
          'locationSummary': _state.locationSummary,
        if (_state.latitude != null) 'latitude': _state.latitude,
        if (_state.longitude != null) 'longitude': _state.longitude,
        if (_state.gender != null) 'gender': _state.gender,
        'interests': CatalogController.instance.resolveInterestSlugs(_state.selectedInterests),
        'isProfileComplete': true,
      };

      AuthUserModel updated;
      try {
        updated = await _apiService.updateMe(payload);
      } on ApiException catch (e) {
        if (e.code == 'USERNAME_TAKEN' && explicitUsername.isEmpty) {
          payload['username'] =
              '${candidateUsername}_${DateTime.now().millisecondsSinceEpoch % 1000}';
          updated = await _apiService.updateMe(payload);
        } else {
          rethrow;
        }
      }

      await _applyRemoteUser(updated);
      _state.usernameError = null;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      if (e.code == 'USERNAME_TAKEN') {
        _state.usernameValidationStatus = UsernameValidationStatus.taken;
        _state.isUsernameAvailable = false;
        _state.usernameError = e.message;
      } else {
        _state.authError = e.message;
      }
      notifyListeners();
      return false;
    } catch (e) {
      debugPrint('[AuthController] saveProfile error: $e');
      _state.authError = 'Failed to save profile to server. Please check your connection.';
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshProfile() async {
    if (!isAuthenticated) return;
    try {
      final user = await _apiService.getMe();
      await _applyRemoteUser(user);
      notifyListeners();
    } catch (e) {
      debugPrint('[AuthController] refreshProfile warning: $e');
    }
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

  Future<({bool success, String message})> deleteAccount() async {
    try {
      if (!isAuthenticated) {
        return (success: false, message: 'No active user session found.');
      }
      final msg = await _apiService.deleteMe();
      try {
        await FirebaseAuth.instance.currentUser?.delete();
      } catch (_) {}
      await signOut();
      return (success: true, message: msg);
    } on ApiException catch (e) {
      return (success: false, message: e.message);
    } catch (e) {
      debugPrint('[AuthController] deleteAccount error: $e');
      return (success: false, message: 'Failed to delete account. Please try again.');
    }
  }

  Future<void> signOut({String? fcmToken}) async {
    final effectiveFcm = fcmToken ?? PushNotificationService.instance.currentFcmToken;
    await _apiService.logout(fcmToken: effectiveFcm);
    SocketService.instance.disconnect(clearRooms: true);
    CommunityRepository().clearCache();
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (_) {}

    _hasActiveJwtSession = false;
    _state.userId = null;
    _state.isGoogleSignedIn = false;
    _state.isGoogleLoading = false;
    _state.authMode = 'phone';
    _state.authProvider = 'whatsapp_otp';
    _state.authError = null;
    _state.emailError = null;
    _state.phoneError = null;
    _state.otpError = null;
    _state.otp = '';
    _resetProfileFieldsForNewSession();
    ProfileController.instance.clear();
    BookingsController.instance.clear();
    CommunitiesController.instance.clear();
    _state.currentStep = 1;
    notifyListeners();
  }

  void _resetProfileFieldsForNewSession() {
    _state.isProfileComplete = false;
    _state.firstName = '';
    _state.lastName = '';
    _state.username = '';
    _state.checkedUsername = null;
    _state.isUsernameAvailable = false;
    _state.usernameValidationStatus = UsernameValidationStatus.idle;
    _state.usernameError = null;
    _state.email = '';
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
    _state.avatarUrl = null;
    _state.profileCreatedAt = null;
    _state.googleEmail = null;
    _state.googleDisplayName = null;
    _state.googlePhotoUrl = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _usernameDebounceTimer?.cancel();
    super.dispose();
  }
}
