import 'dart:async';
import 'package:flutter/material.dart';
import '../controllers/auth_controller.dart';
import '../models/activity_model.dart';
import '../repositories/activity_repository.dart';

class ActivitiesController extends ChangeNotifier {
  static final ActivitiesController _instance = ActivitiesController._internal();
  factory ActivitiesController() => _instance;

  final ActivityRepository _activityRepository = ActivityRepository();
  StreamSubscription<List<ActivityModel>>? _activitiesSubscription;
  StreamSubscription<List<ActivityModel>>? _userActivitiesSubscription;
  String? _boundAuthUid;

  int _selectedDateIndex = 0;
  String _selectedFilterId = 'all';
  String _selectedLocation = 'Bhavnagar';

  int get selectedDateIndex => _selectedDateIndex;
  String get selectedFilterId => _selectedFilterId;
  String get selectedLocation => _selectedLocation;
  String get userName => AuthController.instance.state.displayName;

  late List<DateItemModel> _dates;
  late List<FilterChipModel> _filters;
  List<ActivityModel> _allActivities = [];
  List<ActivityModel> _userActivities = [];
  late List<PlayerModel> _quickInvites;

  final Set<String> _pendingRequestActivityIds = {};

  List<DateItemModel> get dates => _dates;
  List<FilterChipModel> get filters => _filters;
  List<ActivityModel> get userActivities =>
      _userActivities.where((a) => !a.isExpired).toList();
  List<PlayerModel> get quickInvites => _quickInvites;

  bool isRequestPending(String activityId) =>
      _pendingRequestActivityIds.contains(activityId);

  void addPendingRequest(String activityId) {
    _pendingRequestActivityIds.add(activityId);
    notifyListeners();
  }

  ActivitiesController._internal() {
    _initializeData();
    _boundAuthUid = AuthController.instance.currentUserId;
    AuthController.instance.addListener(_onAuthStateChanged);
    _startRealtimeSubscription();
  }

  void _onAuthStateChanged() {
    final nextUid = AuthController.instance.currentUserId;
    if (nextUid != _boundAuthUid) {
      _boundAuthUid = nextUid;
      if (nextUid == null || nextUid.isEmpty) {
        _pendingRequestActivityIds.clear();
      }
      _startRealtimeSubscription();
    }
  }

  void _startRealtimeSubscription() {
    _activitiesSubscription?.cancel();
    _userActivitiesSubscription?.cancel();

    final currentUid = AuthController.instance.currentUserId;
    final authState = AuthController.instance.state;

    _activitiesSubscription = _activityRepository
        .watchActivities(
          currentUid: currentUid,
          city: authState.selectedCity.isNotEmpty ? authState.selectedCity : null,
          lat: authState.latitude,
          lng: authState.longitude,
          radiusKm: _selectedFilterId == 'distance' ? 25 : null,
        )
        .listen((remoteActivities) {
      _allActivities = remoteActivities.where((a) => !a.isExpired).toList();
      notifyListeners();
    }, onError: (error) {
      debugPrint('Error fetching explore activities: $error');
    });

    if (currentUid != null && currentUid.isNotEmpty) {
      _userActivitiesSubscription = _activityRepository
          .watchUserUpcomingActivities(currentUid)
          .listen((upcoming) {
        _userActivities = upcoming.where((a) => !a.isExpired).toList();
        notifyListeners();
      }, onError: (error) {
        debugPrint('Error fetching upcoming activities: $error');
      });

      _activityRepository.getMyJoinedAndPendingActivities(currentUid).then((mine) {
        _pendingRequestActivityIds
          ..clear()
          ..addAll(mine.pendingRequests.map((a) => a.id));
        notifyListeners();
      }).catchError((_) {});
    } else {
      _userActivities = [];
      _pendingRequestActivityIds.clear();
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    _startRealtimeSubscription();
  }

  void reset() {
    _selectedDateIndex = 0;
    _selectedFilterId = 'all';
    _initializeData();
    _startRealtimeSubscription();
    notifyListeners();
  }

  String _getShortDayName(int weekday) {
    const days = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    return days[(weekday - 1) % 7];
  }

  void _initializeData() {
    final now = DateTime.now();

    _dates = List.generate(180, (index) {
      final date = now.add(Duration(days: index));
      final dayName = index == 0 ? 'TODAY' : _getShortDayName(date.weekday);
      return DateItemModel(
        dayName: dayName,
        dayNumber: '${date.day}',
        date: date,
        isSelected: index == 0,
      );
    });

    _filters = [
      const FilterChipModel(
        id: 'all',
        label: 'All Activities',
        icon: Icons.explore_outlined,
        isSelected: true,
      ),
      const FilterChipModel(
        id: 'distance',
        label: 'Within 25 km',
        icon: Icons.location_on_outlined,
        isSelected: false,
      ),
      const FilterChipModel(
        id: 'time',
        label: 'Any time',
        icon: Icons.access_time_rounded,
        isSelected: false,
      ),
    ];

    _allActivities = [];
    _userActivities = [];
    _quickInvites = [];
  }

  List<ActivityModel> get activities {
    final nonExpired = _allActivities.where((a) {
      if (a.status == 'cancelled' ||
          a.status == 'completed' ||
          a.status == 'expired') {
        return false;
      }
      if (a.isExpired) return false;
      return true;
    }).toList();

    if (_selectedFilterId == 'date' &&
        _dates.isNotEmpty &&
        _selectedDateIndex >= 0 &&
        _selectedDateIndex < _dates.length) {
      final selectedDate = _dates[_selectedDateIndex].date;
      final filtered = nonExpired.where((a) {
        if (a.date == null) return false;
        return a.date!.year == selectedDate.year &&
            a.date!.month == selectedDate.month &&
            a.date!.day == selectedDate.day;
      }).toList();
      return filtered.isNotEmpty ? filtered : nonExpired;
    }

    return nonExpired;
  }

  void selectDate(int index) {
    if (index < 0 || index >= _dates.length) return;
    _selectedDateIndex = index;
    for (int i = 0; i < _dates.length; i++) {
      _dates[i] = _dates[i].copyWith(isSelected: i == index);
    }
    _selectedFilterId = 'date';
    notifyListeners();
  }

  void selectDateByDateTime(DateTime targetDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final normalizedTarget =
        DateTime(targetDate.year, targetDate.month, targetDate.day);
    final clampedTarget =
        normalizedTarget.isBefore(today) ? today : normalizedTarget;

    final index = _dates.indexWhere((d) =>
        d.date.year == clampedTarget.year &&
        d.date.month == clampedTarget.month &&
        d.date.day == clampedTarget.day);
    if (index != -1) {
      selectDate(index);
    } else {
      final dayName = _getShortDayName(clampedTarget.weekday);
      final newItem = DateItemModel(
        dayName: dayName,
        dayNumber: '${clampedTarget.day}',
        date: clampedTarget,
        isSelected: true,
      );
      _dates.add(newItem);
      _dates.sort((a, b) => a.date.compareTo(b.date));
      final newIndex = _dates.indexWhere((d) =>
          d.date.year == clampedTarget.year &&
          d.date.month == clampedTarget.month &&
          d.date.day == clampedTarget.day);
      selectDate(newIndex != -1 ? newIndex : 0);
    }
  }

  void selectFilter(String filterId) {
    _selectedFilterId = filterId;
    for (int i = 0; i < _filters.length; i++) {
      _filters[i] = _filters[i].copyWith(isSelected: _filters[i].id == filterId);
    }
    notifyListeners();
  }

  void toggleFilter(String filterId) {
    final index = _filters.indexWhere((f) => f.id == filterId);
    if (index != -1) {
      final current = _filters[index].isSelected;
      _filters[index] = _filters[index].copyWith(isSelected: !current);
      if (!current) {
        _selectedFilterId = filterId;
      }
      notifyListeners();
    }
  }

  void updateLocation(String location) {
    _selectedLocation = location;
    _startRealtimeSubscription();
    notifyListeners();
  }

  void addActivity(ActivityModel activity) {
    if (activity.id.isEmpty) return;

    final hostActivity = activity.copyWith(
      isHost: true,
      venueConfirmed: true,
      membershipStatus: ActivityMembershipStatus.host,
    );

    if (!_allActivities.any((a) => a.id == hostActivity.id)) {
      _allActivities.insert(0, hostActivity);
    }
    if (!_userActivities.any((a) => a.id == hostActivity.id)) {
      _userActivities.insert(0, hostActivity);
    }
    notifyListeners();
  }

  Future<void> updateActivity(
    ActivityModel updatedActivity, {
    ActivityModel? previousActivity,
  }) async {
    await _activityRepository.updateActivity(
      updatedActivity,
      previousActivity: previousActivity,
    );
    final allIndex =
        _allActivities.indexWhere((a) => a.id == updatedActivity.id);
    if (allIndex != -1) {
      _allActivities[allIndex] = updatedActivity;
    }
    final userIndex =
        _userActivities.indexWhere((a) => a.id == updatedActivity.id);
    if (userIndex != -1) {
      _userActivities[userIndex] = updatedActivity;
    }
    notifyListeners();
  }

  Future<bool> deleteActivity(String activityId) async {
    final success = await _activityRepository.deleteActivity(activityId);
    if (success) {
      _allActivities.removeWhere((a) => a.id == activityId);
      _userActivities.removeWhere((a) => a.id == activityId);
      notifyListeners();
    }
    return success;
  }

  Future<bool> removePlayerFromActivity(
      String activityId, String playerId) async {
    return _activityRepository.removeParticipant(activityId, playerId);
  }

  @override
  void dispose() {
    AuthController.instance.removeListener(_onAuthStateChanged);
    _activitiesSubscription?.cancel();
    _userActivitiesSubscription?.cancel();
    super.dispose();
  }
}
