import '../../../core/network/api_client.dart';
import '../models/community_models.dart';

/// REST client for `/api/communities` and membership endpoints (Module 4).
class CommunitiesApiService {
  final ApiClient _client;

  CommunitiesApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<CommunitiesFeedResponse> fetchCommunities() async {
    final hasSession = await _client.tokenStorage.hasSession();
    final data = await _client.get(
      '/api/communities',
      requiresAuth: hasSession,
    );

    List<CommunityDto> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => CommunityDto.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    return CommunitiesFeedResponse(
      joinedCommunities: parseList(data['joinedCommunities']),
      discoverCommunities: parseList(data['discoverCommunities']),
    );
  }

  Future<bool> joinCommunity(String communityId) async {
    final data = await _client.post(
      '/api/communities/${Uri.encodeComponent(communityId)}/join',
      requiresAuth: true,
      body: const {},
    );
    return data['success'] == true;
  }

  Future<bool> leaveCommunity(String communityId) async {
    final data = await _client.post(
      '/api/communities/${Uri.encodeComponent(communityId)}/leave',
      requiresAuth: true,
      body: const {},
    );
    return data['success'] == true;
  }
}
