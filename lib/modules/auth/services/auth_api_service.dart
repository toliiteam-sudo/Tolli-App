import 'dart:io';
import '../../../core/config/api_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/auth_session_models.dart';

/// Auth and profile REST client strictly matching `API_CONTRACT.md` (`https://api.tolii.in`).
class AuthApiService {
  final ApiClient _client;

  AuthApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  /// Requests a 6-digit WhatsApp OTP via Baileys backend (`/api/auth/whatsapp/request-otp`).
  Future<String> requestWhatsappOtp(String phone) async {
    final data = await _client.post(
      '/api/auth/whatsapp/request-otp',
      requiresAuth: false,
      timeout: ApiConfig.otpTimeout,
      body: {'phone': phone.trim()},
    );
    return (data['message'] as String?) ?? 'OTP sent to your WhatsApp.';
  }

  /// Verifies a WhatsApp OTP and persists the returned JWT session tokens.
  Future<AuthSessionResponse> verifyWhatsappOtp({
    required String phone,
    required String otp,
  }) async {
    final data = await _client.post(
      '/api/auth/whatsapp/verify-otp',
      requiresAuth: false,
      timeout: ApiConfig.otpTimeout,
      body: {'phone': phone.trim(), 'otp': otp.trim()},
    );
    return _persistAuthSession(AuthSessionResponse.fromJson(data));
  }

  /// Requests an Email OTP (`/api/auth/request-otp`).
  Future<String> requestEmailOtp(String email) async {
    final data = await _client.post(
      '/api/auth/request-otp',
      requiresAuth: false,
      timeout: ApiConfig.otpTimeout,
      body: {'email': email.trim()},
    );
    return (data['message'] as String?) ?? 'OTP sent to your email.';
  }

  /// Verifies an Email OTP and persists the returned JWT session tokens.
  Future<AuthSessionResponse> verifyEmailOtp({
    required String email,
    required String otp,
  }) async {
    final data = await _client.post(
      '/api/auth/verify-otp',
      requiresAuth: false,
      timeout: ApiConfig.otpTimeout,
      body: {'email': email.trim(), 'otp': otp.trim()},
    );
    return _persistAuthSession(AuthSessionResponse.fromJson(data));
  }

  /// Exchanges a Firebase Google Sign-In ID token for TOLII backend JWT tokens.
  Future<AuthSessionResponse> authenticateWithGoogleIdToken(String idToken) async {
    final data = await _client.post(
      '/api/auth/google',
      requiresAuth: false,
      body: {'idToken': idToken},
    );
    return _persistAuthSession(AuthSessionResponse.fromJson(data));
  }

  /// Fetches the currently authenticated user's profile (`/api/users/me`).
  Future<AuthUserModel> getMe() async {
    final data = await _client.get('/api/users/me', requiresAuth: true);
    final userMap = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : data;
    return AuthUserModel.fromJson(userMap);
  }

  /// Checks atomic username availability (`/api/users/username-available`).
  Future<bool> isUsernameAvailable(String username) async {
    final data = await _client.get(
      '/api/users/username-available',
      query: {'username': username.trim()},
      requiresAuth: true,
    );
    return data['available'] == true;
  }

  /// Updates onboarding or profile fields atomically via `PATCH /api/users/me`.
  Future<AuthUserModel> updateMe(Map<String, dynamic> payload) async {
    final data = await _client.patch(
      '/api/users/me',
      requiresAuth: true,
      body: payload,
    );
    final userMap = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : data;
    return AuthUserModel.fromJson(userMap);
  }

  /// Uploads a profile photo via `POST /api/media/upload` (`purpose: 'profile_photo'`).
  Future<String?> uploadProfilePhoto(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final filename = filePath.split(RegExp(r'[/\\]')).last;
    final data = await _client.postMultipart(
      '/api/media/upload',
      fileField: 'file',
      fileBytes: bytes,
      filename: filename.isNotEmpty ? filename : 'profile.jpg',
      fields: const {'purpose': 'profile_photo'},
      requiresAuth: true,
    );
    return (data['url'] ?? data['publicUrl'])?.toString();
  }

  /// Deletes/anonymizes the current user's account (`DELETE /api/users/me`).
  Future<String> deleteMe() async {
    final data = await _client.delete('/api/users/me', requiresAuth: true);
    return (data['message'] as String?) ?? 'Your TOLII account has been deleted.';
  }

  /// Revokes refresh token and clears stored JWT credentials cleanly.
  Future<void> logout({String? fcmToken}) async {
    final refreshToken = await _client.tokenStorage.getRefreshToken();
    try {
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _client.post(
          '/api/auth/logout',
          requiresAuth: true,
          body: {
            'refreshToken': refreshToken,
            if (fcmToken != null && fcmToken.isNotEmpty) 'fcmToken': fcmToken,
          },
        );
      }
    } catch (_) {
      // Best-effort remote revocation; always clear local tokens.
    } finally {
      await _client.tokenStorage.clearSession();
    }
  }

  Future<AuthSessionResponse> _persistAuthSession(AuthSessionResponse session) async {
    if (session.accessToken.isEmpty || session.refreshToken.isEmpty) {
      throw const ApiException(
        statusCode: 500,
        code: 'INVALID_SESSION_RESPONSE',
        message: 'Server did not return valid session tokens.',
      );
    }
    await _client.tokenStorage.saveSession(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
      userId: session.user.id,
    );
    return session;
  }
}
