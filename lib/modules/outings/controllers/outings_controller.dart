import 'package:flutter/foundation.dart';
import '../data/outing_dummy_data.dart';
import '../models/outing_models.dart';
import '../services/outings_api_service.dart';

class OutingsController extends ChangeNotifier {
  static final OutingsController _instance = OutingsController._internal();
  factory OutingsController() => _instance;
  static OutingsController get instance => _instance;

  OutingsApiService _api;
  List<OutingPlaceModel> _outings = const [];
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  String? _errorMessage;

  String _selectedCategory = 'All';
  String _selectedFilter = 'all';
  String _searchQuery = '';
  String? _city;
  double? _lat;
  double? _lng;

  OutingsController._internal() : _api = OutingsApiService();

  @visibleForTesting
  void configureForTest({OutingsApiService? apiService}) {
    if (apiService != null) _api = apiService;
    _outings = const [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    _selectedCategory = 'All';
    _selectedFilter = 'all';
    _searchQuery = '';
  }

  OutingsApiService get api => _api;
  List<OutingPlaceModel> get outings => _outings;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  String? get errorMessage => _errorMessage;
  String get selectedCategory => _selectedCategory;
  String get selectedFilter => _selectedFilter;
  String get searchQuery => _searchQuery;

  Future<void> loadOutings({
    String? city,
    double? lat,
    double? lng,
    String? category,
    String? filter,
    String? search,
  }) async {
    if (city != null) _city = city;
    if (lat != null) _lat = lat;
    if (lng != null) _lng = lng;
    if (category != null) _selectedCategory = category;
    if (filter != null) _selectedFilter = filter;
    if (search != null) _searchQuery = search;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final remote = await _api.fetchOutings(
        city: _city,
        category: _selectedCategory,
        search: _searchQuery,
        filter: _selectedFilter,
        lat: _lat,
        lng: _lng,
      );
      _outings = remote.isNotEmpty
          ? remote
          : OutingDummyData.filter(
              category: _selectedCategory,
              filter: _selectedFilter,
              search: _searchQuery,
            );
      _hasLoadedOnce = true;
    } catch (e) {
      debugPrint('[OutingsController] loadOutings fallback to demo data: $e');
      _outings = OutingDummyData.filter(
        category: _selectedCategory,
        filter: _selectedFilter,
        search: _searchQuery,
      );
      _hasLoadedOnce = true;
      _errorMessage = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setCategory(String category) {
    if (_selectedCategory == category) return Future.value();
    return loadOutings(category: category);
  }

  Future<void> setFilter(String filter) {
    if (_selectedFilter == filter) return Future.value();
    return loadOutings(filter: filter);
  }

  Future<void> setSearchQuery(String query) {
    final clean = query.trim();
    if (_searchQuery == clean) return Future.value();
    return loadOutings(search: clean);
  }
}
