import '../../../core/network/api_client.dart';
import '../models/catalog_models.dart';

class SportsCatalogResponse {
  final List<SportCategoryModel> exploreCategories;
  final List<SportCategoryModel> venueSports;
  final List<SportCategoryModel> interestOptions;
  final List<SportCategoryModel> all;

  const SportsCatalogResponse({
    required this.exploreCategories,
    required this.venueSports,
    required this.interestOptions,
    required this.all,
  });
}

/// REST client for `/api/catalog/*` and `/api/config`.
class CatalogApiService {
  final ApiClient _client;

  CatalogApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<SportsCatalogResponse> fetchSportsCatalog() async {
    final data = await _client.get('/api/catalog/sports', requiresAuth: false);

    List<SportCategoryModel> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => SportCategoryModel.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    final all = parseList(data['sports']);
    final explore = parseList(data['exploreCategories']);
    final venue = parseList(data['venueSports']);
    final interests = parseList(data['interestOptions']);

    return SportsCatalogResponse(
      exploreCategories:
          explore.isNotEmpty ? explore : all.where((e) => e.isExploreCategory).toList(),
      venueSports: venue.isNotEmpty ? venue : all.where((e) => e.isVenueSport).toList(),
      interestOptions:
          interests.isNotEmpty ? interests : all.where((e) => e.isInterestOption).toList(),
      all: all,
    );
  }

  Future<List<BannerModel>> fetchBanners() async {
    final data = await _client.get('/api/catalog/banners', requiresAuth: false);
    final raw = data['banners'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => BannerModel.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<AppConfigModel> fetchConfig() async {
    final data = await _client.get('/api/config', requiresAuth: false);
    return AppConfigModel.fromJson(data);
  }
}
