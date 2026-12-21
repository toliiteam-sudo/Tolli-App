import 'package:flutter/foundation.dart';
import '../models/catalog_models.dart';
import '../services/catalog_api_service.dart';

/// MVC Controller providing dynamic sports, interests, home banners, and remote config.
class CatalogController extends ChangeNotifier {
  static final CatalogController _instance = CatalogController._internal();
  factory CatalogController() => _instance;
  static CatalogController get instance => _instance;

  CatalogApiService _apiService;
  bool _isLoaded = false;
  bool _isLoading = false;
  String? _errorMessage;

  List<SportCategoryModel> _exploreCategories = _defaultExploreCategories;
  List<SportCategoryModel> _venueSports = _defaultVenueSports;
  List<SportCategoryModel> _interestOptions = _defaultInterests;
  List<SportCategoryModel> _allSports = _defaultInterests;
  List<BannerModel> _banners = _defaultBanners;
  AppConfigModel _appConfig = const AppConfigModel();

  CatalogController._internal() : _apiService = CatalogApiService();

  @visibleForTesting
  void configureForTest({CatalogApiService? apiService}) {
    if (apiService != null) _apiService = apiService;
    _isLoaded = false;
  }

  bool get isLoaded => _isLoaded;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  List<SportCategoryModel> get exploreCategories => _exploreCategories;
  List<SportCategoryModel> get venueSports => _venueSports;
  List<SportCategoryModel> get interestOptions => _interestOptions;
  List<SportCategoryModel> get allSports => _allSports;
  List<BannerModel> get banners => _banners;
  AppConfigModel get appConfig => _appConfig;

  Future<void> loadCatalog({bool forceRefresh = false}) async {
    if (_isLoading) return;
    if (_isLoaded && !forceRefresh) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _apiService.fetchSportsCatalog(),
        _apiService.fetchBanners(),
        _apiService.fetchConfig(),
      ]);

      final sportsRes = results[0] as SportsCatalogResponse;
      final bannersRes = results[1] as List<BannerModel>;
      final configRes = results[2] as AppConfigModel;

      if (sportsRes.all.isNotEmpty) {
        _allSports = sportsRes.all;
        if (sportsRes.exploreCategories.isNotEmpty) {
          _exploreCategories = sportsRes.exploreCategories;
        }
        if (sportsRes.venueSports.isNotEmpty) {
          _venueSports = sportsRes.venueSports;
        }
        if (sportsRes.interestOptions.isNotEmpty) {
          _interestOptions = sportsRes.interestOptions;
        }
      }

      if (bannersRes.isNotEmpty) {
        _banners = bannersRes;
      }
      _appConfig = configRes;
      _isLoaded = true;
    } catch (e) {
      debugPrint('[CatalogController] loadCatalog warning: $e');
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Resolves display interest labels (e.g. 'Box Cricket', 'Cricket') to backend
  /// `sports_categories.slug` or `id` values expected by `PATCH /api/users/me`.
  List<String> resolveInterestSlugs(List<String> selected) {
    final resolved = <String>{};
    for (final raw in selected) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      final lower = clean.toLowerCase();

      SportCategoryModel? match;
      for (final sport in _allSports) {
        if (sport.id.toLowerCase() == lower ||
            sport.slug.toLowerCase() == lower ||
            sport.name.toLowerCase() == lower) {
          match = sport;
          break;
        }
      }

      if (match != null) {
        resolved.add(match.slug.isNotEmpty ? match.slug : match.id);
      } else if (lower == 'cricket') {
        resolved.add('boxCricket');
      } else if (lower == 'café' || lower == 'cafe') {
        resolved.add('cafeHangout');
      } else {
        resolved.add(clean);
      }
    }
    return resolved.toList();
  }

  /// Resolves backend `slug` / `id` interest values back into human-readable display labels.
  List<String> resolveInterestLabels(List<String> rawInterests) {
    final labels = <String>[];
    final seen = <String>{};
    for (final raw in rawInterests) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      final lower = clean.toLowerCase();
      String label = clean;
      for (final sport in _allSports) {
        if (sport.id.toLowerCase() == lower ||
            sport.slug.toLowerCase() == lower ||
            sport.name.toLowerCase() == lower) {
          label = sport.name;
          break;
        }
      }
      if (seen.add(label.toLowerCase())) {
        labels.add(label);
      }
    }
    return labels;
  }

  static const List<SportCategoryModel> _defaultExploreCategories = [
    SportCategoryModel(
      id: 'sport_box_cricket',
      slug: 'boxCricket',
      name: 'Box Cricket',
      iconKey: 'box_cricket',
      bgHex: '#EFF6FF',
      isExploreCategory: true,
      isVenueSport: true,
      sortOrder: 1,
    ),
    SportCategoryModel(
      id: 'sport_pickleball',
      slug: 'pickleball',
      name: 'Pickleball',
      iconKey: 'pickleball',
      bgHex: '#F0FDF4',
      isExploreCategory: true,
      isVenueSport: true,
      sortOrder: 4,
    ),
    SportCategoryModel(
      id: 'sport_cafe_hangouts',
      slug: 'cafeHangout',
      name: 'Cafe Hangouts',
      iconKey: 'cafe',
      bgHex: '#FFF7ED',
      isExploreCategory: true,
      isVenueSport: false,
      sortOrder: 20,
    ),
    SportCategoryModel(
      id: 'sport_badminton',
      slug: 'badminton',
      name: 'Badminton',
      iconKey: 'badminton',
      bgHex: '#FEF3C7',
      isExploreCategory: true,
      isVenueSport: true,
      sortOrder: 3,
    ),
  ];

  static const List<SportCategoryModel> _defaultVenueSports = [
    SportCategoryModel(id: 'sport_box_cricket', slug: 'boxCricket', name: 'Box Cricket', iconKey: 'box_cricket', isVenueSport: true),
    SportCategoryModel(id: 'sport_football', slug: 'football', name: 'Football', iconKey: 'football', isVenueSport: true),
    SportCategoryModel(id: 'sport_badminton', slug: 'badminton', name: 'Badminton', iconKey: 'badminton', isVenueSport: true),
    SportCategoryModel(id: 'sport_pickleball', slug: 'pickleball', name: 'Pickleball', iconKey: 'pickleball', isVenueSport: true),
    SportCategoryModel(id: 'sport_tennis', slug: 'tennis', name: 'Tennis', iconKey: 'tennis', isVenueSport: true),
  ];

  static const List<SportCategoryModel> _defaultInterests = [
    SportCategoryModel(id: 'sport_box_cricket', slug: 'boxCricket', name: 'Box Cricket', iconKey: 'box_cricket', isExploreCategory: true, isVenueSport: true),
    SportCategoryModel(id: 'sport_football', slug: 'football', name: 'Football', iconKey: 'football', isVenueSport: true),
    SportCategoryModel(id: 'sport_badminton', slug: 'badminton', name: 'Badminton', iconKey: 'badminton', isExploreCategory: true, isVenueSport: true),
    SportCategoryModel(id: 'sport_pickleball', slug: 'pickleball', name: 'Pickleball', iconKey: 'pickleball', isExploreCategory: true, isVenueSport: true),
    SportCategoryModel(id: 'sport_table_tennis', slug: 'tableTennis', name: 'Table Tennis', iconKey: 'table_tennis'),
    SportCategoryModel(id: 'sport_basketball', slug: 'basketball', name: 'Basketball', iconKey: 'basketball'),
    SportCategoryModel(id: 'sport_running', slug: 'running', name: 'Running', iconKey: 'running'),
    SportCategoryModel(id: 'sport_cycling', slug: 'cycling', name: 'Cycling', iconKey: 'cycling'),
    SportCategoryModel(id: 'sport_gaming', slug: 'gaming', name: 'Gaming', iconKey: 'gaming'),
    SportCategoryModel(id: 'sport_hiking', slug: 'hiking', name: 'Hiking', iconKey: 'hiking'),
    SportCategoryModel(id: 'sport_yoga', slug: 'yoga', name: 'Yoga', iconKey: 'yoga'),
    SportCategoryModel(id: 'sport_dance', slug: 'dance', name: 'Dance', iconKey: 'dance'),
    SportCategoryModel(id: 'sport_gym', slug: 'gym', name: 'Gym', iconKey: 'gym'),
    SportCategoryModel(id: 'sport_shopping', slug: 'shopping', name: 'Shopping', iconKey: 'shopping'),
    SportCategoryModel(id: 'sport_photography', slug: 'photography', name: 'Photography', iconKey: 'photography'),
    SportCategoryModel(id: 'sport_volleyball', slug: 'volleyball', name: 'Volleyball', iconKey: 'volleyball'),
    SportCategoryModel(id: 'sport_movies', slug: 'movies', name: 'Movies', iconKey: 'movies'),
    SportCategoryModel(id: 'sport_walking', slug: 'walking', name: 'Walking', iconKey: 'walking'),
    SportCategoryModel(id: 'sport_hangouts', slug: 'hangouts', name: 'Hangouts', iconKey: 'hangouts'),
    SportCategoryModel(id: 'sport_cafe_hangouts', slug: 'cafeHangout', name: 'Cafe Hangouts', iconKey: 'cafe', isExploreCategory: true),
  ];

  static const List<BannerModel> _defaultBanners = [
    BannerModel(
      id: 'banner_1',
      badge: 'EXPLORE NEARBY',
      title: 'Find Your Next Game',
      subtitle: 'Join verified sports matches & social hangouts happening today.',
      gradientStartHex: '#063E9E',
      gradientEndHex: '#0284C7',
      imageKey: 'banner_explore',
      ctaRoute: 'tab:explore',
      sortOrder: 1,
    ),
    BannerModel(
      id: 'banner_2',
      badge: 'COMMUNITY VIBES',
      title: 'Meet. Play. Repeat.',
      subtitle: 'Connect with local players, book turfs, and build your squad.',
      gradientStartHex: '#0F766E',
      gradientEndHex: '#10B981',
      imageKey: 'banner_community',
      ctaRoute: 'tab:venues',
      sortOrder: 2,
    ),
    BannerModel(
      id: 'banner_3',
      badge: 'HOST A MATCH',
      title: 'Host Your Own Match',
      subtitle: 'Pick a venue, set your rules, and invite players in seconds.',
      gradientStartHex: '#7C3AED',
      gradientEndHex: '#EC4899',
      imageKey: 'banner_host',
      ctaRoute: 'action:host',
      sortOrder: 3,
    ),
  ];
}
