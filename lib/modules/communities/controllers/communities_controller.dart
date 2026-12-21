import 'package:flutter/foundation.dart';
import '../../chat/models/chat_module_models.dart';
import '../models/community_models.dart';
import '../services/communities_api_service.dart';

/// MVC Controller managing Joined & Discover public communities from `/api/communities` (Module 4).
class CommunitiesController extends ChangeNotifier {
  static final CommunitiesController _instance = CommunitiesController._internal();
  factory CommunitiesController() => _instance;
  static CommunitiesController get instance => _instance;

  CommunitiesApiService _apiService;
  List<CommunityDto> _joinedCommunities = const [];
  List<CommunityDto> _discoverCommunities = const [];
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  String? _errorMessage;

  CommunitiesController._internal() : _apiService = CommunitiesApiService();

  @visibleForTesting
  void configureForTest({CommunitiesApiService? apiService}) {
    if (apiService != null) _apiService = apiService;
    _joinedCommunities = const [];
    _discoverCommunities = const [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
  }

  List<CommunityDto> get joinedCommunities => _joinedCommunities;
  List<CommunityDto> get discoverCommunities => _discoverCommunities;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  String? get errorMessage => _errorMessage;

  Future<void> loadCommunities() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _apiService.fetchCommunities();
      _joinedCommunities = res.joinedCommunities;
      _discoverCommunities = res.discoverCommunities;
      _hasLoadedOnce = true;
    } catch (e) {
      debugPrint('[CommunitiesController] loadCommunities error: $e');
      _errorMessage = 'Unable to load communities. Please check your connection.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> joinCommunity(String communityId) async {
    if (communityId.trim().isEmpty) return false;
    try {
      final ok = await _apiService.joinCommunity(communityId);
      if (ok) {
        await loadCommunities();
      }
      return ok;
    } catch (e) {
      debugPrint('[CommunitiesController] joinCommunity error: $e');
      return false;
    }
  }

  Future<bool> leaveCommunity(String communityId) async {
    if (communityId.trim().isEmpty) return false;
    try {
      final ok = await _apiService.leaveCommunity(communityId);
      if (ok) {
        await loadCommunities();
      }
      return ok;
    } catch (e) {
      debugPrint('[CommunitiesController] leaveCommunity error: $e');
      return false;
    }
  }

  ChatGroupItem? lookupCachedCommunity(String id) {
    for (final c in _joinedCommunities) {
      if (c.id == id) return c.toChatGroupItem();
    }
    for (final c in _discoverCommunities) {
      if (c.id == id) return c.toChatGroupItem();
    }
    return null;
  }

  void clear() {
    _joinedCommunities = const [];
    _discoverCommunities = const [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    notifyListeners();
  }
}
