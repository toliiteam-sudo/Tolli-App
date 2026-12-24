import '../../../core/network/api_client.dart';
import '../models/outing_models.dart';

/// REST client for Outing Places & Experiences (`/api/outings/*`).
/// Upcoming group activities reuse the existing TOLII `ActivitiesController`.
class OutingsApiService {
  final ApiClient _client;

  OutingsApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<List<OutingPlaceModel>> fetchOutings({
    String? city,
    String? category,
    String? search,
    String? filter,
    double? lat,
    double? lng,
  }) async {
    final data = await _client.get(
      '/api/outings',
      requiresAuth: false,
      query: {
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        if (category != null && category.trim().isNotEmpty && category != 'All')
          'category': category.trim(),
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (filter != null && filter.trim().isNotEmpty && filter != 'all')
          'filter': filter.trim(),
        'lat': ?lat,
        'lng': ?lng,
      },
    );

    final raw = data['outings'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => OutingPlaceModel.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<OutingPlaceModel?> fetchOutingDetails(String outingId) async {
    final data = await _client.get(
      '/api/outings/${Uri.encodeComponent(outingId)}',
      requiresAuth: false,
    );
    final raw = data['outing'];
    if (raw is! Map) return null;
    return OutingPlaceModel.fromJson(Map<String, dynamic>.from(raw));
  }

  Future<OutingReviewModel?> submitReview({
    required String outingId,
    required int rating,
    required String comment,
  }) async {
    final data = await _client.post(
      '/api/outings/${Uri.encodeComponent(outingId)}/reviews',
      requiresAuth: true,
      body: {
        'rating': rating.clamp(1, 5),
        'comment': comment.trim(),
      },
    );
    final raw = data['review'];
    if (raw is! Map) return null;
    return OutingReviewModel.fromJson(Map<String, dynamic>.from(raw));
  }
}
