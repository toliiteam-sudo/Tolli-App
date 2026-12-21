import 'package:flutter/foundation.dart';
import '../models/activity_summary_model.dart';
import '../services/profile_api_service.dart';

/// MVC Controller managing dynamic Profile Activity Summary & Fitness Sync (Module 2).
class ProfileController extends ChangeNotifier {
  static final ProfileController _instance = ProfileController._internal();
  factory ProfileController() => _instance;
  static ProfileController get instance => _instance;

  ProfileApiService _apiService;
  ActivitySummaryModel _summary = const ActivitySummaryModel();
  bool _isLoadingSummary = false;
  String? _summaryError;

  ProfileController._internal() : _apiService = ProfileApiService();

  @visibleForTesting
  void configureForTest({ProfileApiService? apiService}) {
    if (apiService != null) _apiService = apiService;
  }

  ActivitySummaryModel get summary => _summary;
  bool get isLoadingSummary => _isLoadingSummary;
  String? get summaryError => _summaryError;

  Future<void> loadActivitySummary() async {
    if (_isLoadingSummary) return;
    _isLoadingSummary = true;
    _summaryError = null;
    notifyListeners();

    try {
      _summary = await _apiService.getActivitySummary();
    } catch (e) {
      debugPrint('[ProfileController] loadActivitySummary error: $e');
      _summaryError = 'Unable to load activity summary right now.';
    } finally {
      _isLoadingSummary = false;
      notifyListeners();
    }
  }

  Future<void> syncTodayFitness({
    required int steps,
    required int calories,
    required double distanceKm,
    String source = 'google_fit',
  }) async {
    if (steps <= 0 && calories <= 0 && distanceKm <= 0) return;
    final now = DateTime.now();
    final dateStr =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    try {
      await _apiService.syncFitness(
        date: dateStr,
        steps: steps,
        calories: calories,
        distanceKm: distanceKm,
        source: source,
      );
    } catch (e) {
      debugPrint('[ProfileController] syncTodayFitness warning: $e');
    }
  }

  void clear() {
    _summary = const ActivitySummaryModel();
    _isLoadingSummary = false;
    _summaryError = null;
    notifyListeners();
  }
}
