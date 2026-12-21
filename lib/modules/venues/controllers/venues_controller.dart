import 'package:flutter/foundation.dart';
import '../models/venue_models.dart';
import '../services/venues_api_service.dart';

/// MVC Controller managing Venues discovery, filters & search (Module 3).
class VenuesController extends ChangeNotifier {
  static final VenuesController _instance = VenuesController._internal();
  factory VenuesController() => _instance;
  static VenuesController get instance => _instance;

  VenuesApiService _apiService;
  List<VenueModel> _venues = const [];
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  String? _errorMessage;

  String _selectedSport = 'All';
  String _selectedFilter = 'all'; // 'all' | 'popular' | 'nearby' | 'top_rated' | 'bookable'
  String _searchQuery = '';
  String? _city;
  double? _lat;
  double? _lng;

  VenuesController._internal() : _apiService = VenuesApiService();

  @visibleForTesting
  void configureForTest({VenuesApiService? apiService}) {
    if (apiService != null) _apiService = apiService;
    _venues = const [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    _selectedSport = 'All';
    _selectedFilter = 'all';
    _searchQuery = '';
    _city = null;
    _lat = null;
    _lng = null;
  }

  List<VenueModel> get venues => _venues;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  String? get errorMessage => _errorMessage;
  String get selectedSport => _selectedSport;
  String get selectedFilter => _selectedFilter;
  String get searchQuery => _searchQuery;

  Future<void> loadVenues({
    String? city,
    double? lat,
    double? lng,
    String? sport,
    String? filter,
    String? search,
  }) async {
    if (city != null) _city = city;
    if (lat != null) _lat = lat;
    if (lng != null) _lng = lng;
    if (sport != null) _selectedSport = sport;
    if (filter != null) _selectedFilter = filter;
    if (search != null) _searchQuery = search;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      String? sortParam;
      String? filterParam;
      if (_selectedFilter == 'popular') {
        filterParam = 'popular';
        sortParam = 'popular';
      } else if (_selectedFilter == 'nearby') {
        filterParam = 'nearby';
        sortParam = 'nearby';
      } else if (_selectedFilter == 'top_rated') {
        sortParam = 'top_rated';
      } else if (_selectedFilter == 'bookable') {
        filterParam = 'bookable';
      }

      _venues = await _apiService.fetchVenues(
        city: _city,
        sport: _selectedSport,
        search: _searchQuery,
        lat: _lat,
        lng: _lng,
        filter: filterParam,
        sort: sortParam,
      );
      _hasLoadedOnce = true;
    } catch (e) {
      debugPrint('[VenuesController] loadVenues error: $e');
      _errorMessage = 'Unable to load venues. Please check your connection and try again.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshVenues() => loadVenues();

  Future<void> setSport(String sport) async {
    if (_selectedSport == sport && _hasLoadedOnce) return;
    await loadVenues(sport: sport);
  }

  Future<void> setFilter(String filter) async {
    if (_selectedFilter == filter && _hasLoadedOnce) return;
    await loadVenues(filter: filter);
  }

  Future<void> setSearchQuery(String query) => loadVenues(search: query);

  Future<void> resetFilters() =>
      loadVenues(sport: 'All', filter: 'all', search: '');

  Future<VenueModel?> fetchVenueDetail(String venueId) async {
    try {
      return await _apiService.fetchVenueById(venueId);
    } catch (e) {
      debugPrint('[VenuesController] fetchVenueDetail warning: $e');
      return null;
    }
  }
}
