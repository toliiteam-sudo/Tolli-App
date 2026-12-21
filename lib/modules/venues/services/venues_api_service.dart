import '../../../core/network/api_client.dart';
import '../models/venue_models.dart';

/// REST client for `/api/venues` and `/api/venues/:venueId` (Module 3).
class VenuesApiService {
  final ApiClient _client;

  VenuesApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<List<VenueModel>> fetchVenues({
    String? city,
    String? sport,
    String? search,
    double? lat,
    double? lng,
    String? filter,
    String? sort,
    int? limit,
  }) async {
    final query = <String, dynamic>{};
    if (city != null && city.trim().isNotEmpty && city.trim().toLowerCase() != 'all') {
      query['city'] = city.trim();
    }
    if (sport != null && sport.trim().isNotEmpty && sport.trim().toLowerCase() != 'all') {
      query['sport'] = sport.trim();
    }
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (lat != null && lng != null) {
      query['lat'] = lat;
      query['lng'] = lng;
    }
    if (filter != null && filter.trim().isNotEmpty && filter.trim().toLowerCase() != 'all') {
      query['filter'] = filter.trim();
    }
    if (sort != null && sort.trim().isNotEmpty) {
      query['sort'] = sort.trim();
    }
    if (limit != null && limit > 0) {
      query['limit'] = limit;
    }

    final data = await _client.get(
      '/api/venues',
      query: query.isEmpty ? null : query,
      requiresAuth: false,
    );

    final raw = data['venues'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => VenueModel.fromMap(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<VenueModel> fetchVenueById(String venueId) async {
    final data = await _client.get(
      '/api/venues/$venueId',
      requiresAuth: false,
    );
    final raw = data['venue'] is Map<String, dynamic>
        ? data['venue'] as Map<String, dynamic>
        : data;
    return VenueModel.fromMap(raw);
  }
}
