import 'dart:io';
import '../../../core/network/api_client.dart';
import '../../auth/models/auth_session_models.dart';
import '../models/activity_summary_model.dart';

/// REST client for `/api/users/*` and `/api/media/upload` (`purpose: 'profile_photo'`).
class ProfileApiService {
  final ApiClient _client;

  ProfileApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<AuthUserModel> getMe() async {
    final data = await _client.get('/api/users/me', requiresAuth: true);
    final userMap = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : data;
    return AuthUserModel.fromJson(userMap);
  }

  Future<bool> isUsernameAvailable(String username) async {
    final data = await _client.get(
      '/api/users/username-available',
      query: {'username': username.trim()},
      requiresAuth: true,
    );
    return data['available'] == true;
  }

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

  Future<String> deleteMe() async {
    final data = await _client.delete('/api/users/me', requiresAuth: true);
    return (data['message'] as String?) ?? 'Your TOLII account has been deleted.';
  }

  Future<ActivitySummaryModel> getActivitySummary() async {
    final data = await _client.get('/api/users/me/activity-summary', requiresAuth: true);
    return ActivitySummaryModel.fromJson(data);
  }

  Future<bool> syncFitness({
    required String date,
    required int steps,
    required int calories,
    required double distanceKm,
    String source = 'health_connect',
  }) async {
    final data = await _client.post(
      '/api/users/me/fitness-sync',
      requiresAuth: true,
      body: {
        'date': date,
        'steps': steps,
        'calories': calories,
        'distanceKm': distanceKm,
        'source': source,
      },
    );
    return data['success'] == true;
  }
}
