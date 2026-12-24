import 'package:flutter/foundation.dart';
import '../data/cafe_dummy_data.dart';
import '../models/cafe_models.dart';
import '../services/cafes_api_service.dart';

/// MVC Controller managing Café Discovery, Search/Filters, My Coupons,
/// and the separate Café Owner Management Portal state.
class CafesController extends ChangeNotifier {
  static final CafesController _instance = CafesController._internal();
  factory CafesController() => _instance;
  static CafesController get instance => _instance;

  CafesApiService _api;

  List<CafeModel> _cafes = const [];
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  String? _errorMessage;

  String _selectedCategory = 'All';
  String _selectedFilter = 'all';
  String _searchQuery = '';
  String? _city;
  double? _lat;
  double? _lng;

  List<CafeCouponModel> _myCoupons = const [];
  bool _isLoadingCoupons = false;
  String? _couponsError;

  CafesController._internal() : _api = CafesApiService();

  @visibleForTesting
  void configureForTest({CafesApiService? apiService}) {
    if (apiService != null) _api = apiService;
    _cafes = const [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    _selectedCategory = 'All';
    _selectedFilter = 'all';
    _searchQuery = '';
    _city = null;
    _lat = null;
    _lng = null;
    _myCoupons = const [];
    _isLoadingCoupons = false;
    _couponsError = null;
  }

  CafesApiService get api => _api;
  List<CafeModel> get cafes => _cafes;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  String? get errorMessage => _errorMessage;

  String get selectedCategory => _selectedCategory;
  String get selectedFilter => _selectedFilter;
  String get searchQuery => _searchQuery;

  List<CafeCouponModel> get myCoupons => _myCoupons;
  bool get isLoadingCoupons => _isLoadingCoupons;
  String? get couponsError => _couponsError;

  Future<void> loadCafes({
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
      String? sortParam;
      String? filterParam;
      if (_selectedFilter == 'nearby') {
        filterParam = 'nearby';
        sortParam = 'nearby';
      } else if (_selectedFilter == 'popular') {
        filterParam = 'popular';
        sortParam = 'popular';
      } else if (_selectedFilter == 'top_rated') {
        sortParam = 'top_rated';
      } else if (_selectedFilter == 'has_offers') {
        filterParam = 'has_offers';
      } else if (_selectedFilter == 'budget_friendly') {
        filterParam = 'budget_friendly';
      } else if (_selectedFilter == 'open_now') {
        filterParam = 'open_now';
      }

      final remote = await _api.fetchCafes(
        city: _city,
        category: _selectedCategory,
        search: _searchQuery,
        filter: filterParam,
        sort: sortParam,
        lat: _lat,
        lng: _lng,
      );
      _cafes = remote;
      _hasLoadedOnce = true;
    } catch (e) {
      debugPrint('[CafesController] loadCafes error: $e');
      if (kDebugMode) {
        _cafes = CafeDummyData.filter(
          category: _selectedCategory,
          filter: _selectedFilter,
          search: _searchQuery,
        );
        _hasLoadedOnce = true;
        _errorMessage = null;
      } else {
        _cafes = const [];
        _hasLoadedOnce = true;
        _errorMessage = 'Unable to load cafés. Please try again.';
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setCategory(String category) {
    if (_selectedCategory == category) return Future.value();
    return loadCafes(category: category);
  }

  Future<void> setFilter(String filter) {
    if (_selectedFilter == filter) return Future.value();
    return loadCafes(filter: filter);
  }

  Future<void> setSearchQuery(String query) {
    final clean = query.trim();
    if (_searchQuery == clean) return Future.value();
    return loadCafes(search: clean);
  }

  /// Adds an in-memory debug-only preview coupon (never called in release builds).
  void addDebugPreviewCoupon(CafeCouponModel coupon) {
    if (!kDebugMode) return;
    _myCoupons = [
      coupon,
      ..._myCoupons.where((c) => c.id != coupon.id),
    ];
    _couponsError = null;
    notifyListeners();
  }

  Future<void> loadMyCoupons({String? status}) async {
    _isLoadingCoupons = true;
    _couponsError = null;
    notifyListeners();

    try {
      _myCoupons = await _api.fetchMyCoupons(status: status);
    } catch (e) {
      debugPrint('[CafesController] loadMyCoupons error: $e');
      _couponsError = 'Unable to load your coupons. Please try again.';
    } finally {
      _isLoadingCoupons = false;
      notifyListeners();
    }
  }
}
