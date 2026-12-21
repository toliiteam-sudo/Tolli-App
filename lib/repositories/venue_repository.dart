import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/venue_model.dart';
import '../modules/bookings/models/booking_models.dart';
import '../modules/bookings/services/bookings_api_service.dart';
import '../modules/venues/services/venues_api_service.dart';
import '../utils/booking_time_utils.dart';

/// Module 3 REST-backed VenueRepository replacing legacy Firestore queries.
class VenueRepository {
  static final VenueRepository _instance = VenueRepository._internal();
  factory VenueRepository() => _instance;
  VenueRepository._internal()
      : _venuesApi = VenuesApiService(),
        _bookingsApi = BookingsApiService();

  VenuesApiService _venuesApi;
  BookingsApiService _bookingsApi;

  @visibleForTesting
  void configureForTest({
    VenuesApiService? venuesApi,
    BookingsApiService? bookingsApi,
  }) {
    if (venuesApi != null) _venuesApi = venuesApi;
    if (bookingsApi != null) _bookingsApi = bookingsApi;
    clearAvailabilityCache();
  }

  int _serverClockSkewMs = 0;
  int get serverClockSkewMs => _serverClockSkewMs;

  final Map<String, CourtAvailabilityResponse> _cachedAvailability = {};
  final Map<String, bool> _cachedHolidayByKey = {};

  String _cacheKey(String venueId, String courtId, String dateStr) =>
      '${venueId}_${courtId}_$dateStr';

  @visibleForTesting
  void clearAvailabilityCache() {
    _cachedAvailability.clear();
    _cachedHolidayByKey.clear();
    _serverClockSkewMs = 0;
  }

  CourtAvailabilityResponse? getCachedAvailability(
    String venueId,
    String courtId,
    String dateStr,
  ) =>
      _cachedAvailability[_cacheKey(venueId, courtId, dateStr)];

  /// Filter venues locally by selected sport and search query.
  List<VenueModel> filterVenues(
    List<VenueModel> list, {
    String? selectedSport,
    String? searchQuery,
  }) {
    List<VenueModel> result = list;
    if (selectedSport != null &&
        selectedSport.isNotEmpty &&
        selectedSport != 'All') {
      result = result
          .where((v) => v.supportedSports
              .any((s) => s.toLowerCase() == selectedSport.toLowerCase()))
          .toList();
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = searchQuery.trim().toLowerCase();
      result = result
          .where((v) =>
              v.name.toLowerCase().contains(q) ||
              v.address.toLowerCase().contains(q) ||
              v.city.toLowerCase().contains(q))
          .toList();
    }
    return result;
  }

  Future<List<VenueModel>> getVenues({
    String? city,
    String? selectedSport,
    String? searchQuery,
    double? lat,
    double? lng,
    String? filter,
    String? sort,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    return _venuesApi
        .fetchVenues(
          city: city,
          sport: selectedSport,
          search: searchQuery,
          lat: lat,
          lng: lng,
          filter: filter,
          sort: sort,
        )
        .timeout(timeout);
  }

  Stream<List<VenueModel>> streamVenues({
    String? city,
    String? selectedSport,
    String? searchQuery,
    double? lat,
    double? lng,
    String? filter,
    String? sort,
    Duration timeout = const Duration(seconds: 10),
  }) {
    return Stream.fromFuture(
      getVenues(
        city: city,
        selectedSport: selectedSport,
        searchQuery: searchQuery,
        lat: lat,
        lng: lng,
        filter: filter,
        sort: sort,
        timeout: timeout,
      ),
    );
  }

  Future<VenueModel?> getVenueById(String venueId) async {
    try {
      return await _venuesApi.fetchVenueById(venueId);
    } catch (e) {
      debugPrint('[VenueRepository] getVenueById error: $e');
      return null;
    }
  }

  /// Fetch authoritative 30-min slots from `GET /api/bookings/availability`.
  Future<CourtAvailabilityResponse> getCourtAvailability({
    required String venueId,
    required String courtId,
    required String dateStr,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final res = await _bookingsApi
        .getCourtAvailability(
          venueId: venueId,
          courtId: courtId,
          date: dateStr,
        )
        .timeout(timeout);
    final key = _cacheKey(venueId, courtId, dateStr);
    _cachedAvailability[key] = res;
    _cachedHolidayByKey[key] = res.isHoliday;
    return res;
  }

  Future<List<VenueSlotModel>> getSlots({
    required String venueId,
    required CourtModel court,
    required String dateStr,
    String? operatingHours,
    int? utcOffsetMinutes,
    List<String> closedDates = const [],
    List<Map<String, dynamic>> blockedIntervals = const [],
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final avail = await getCourtAvailability(
      venueId: venueId,
      courtId: court.id,
      dateStr: dateStr,
      timeout: timeout,
    );
    return avail.slots;
  }

  Stream<List<VenueSlotModel>> streamSlots({
    required String venueId,
    required CourtModel court,
    required String dateStr,
    String? operatingHours,
    int? utcOffsetMinutes,
    List<String> closedDates = const [],
    List<Map<String, dynamic>> blockedIntervals = const [],
    Duration timeout = const Duration(seconds: 10),
  }) {
    late StreamController<List<VenueSlotModel>> controller;
    Timer? refreshTimer;
    bool disposed = false;

    Future<void> fetchAndEmit() async {
      try {
        final slots = await getSlots(
          venueId: venueId,
          court: court,
          dateStr: dateStr,
          operatingHours: operatingHours,
          utcOffsetMinutes: utcOffsetMinutes,
          closedDates: closedDates,
          blockedIntervals: blockedIntervals,
          timeout: timeout,
        );
        if (!disposed && !controller.isClosed) {
          controller.add(slots);
        }
      } catch (e) {
        if (!disposed && !controller.isClosed) {
          controller.addError(e);
        }
      }
    }

    controller = StreamController<List<VenueSlotModel>>(
      onListen: () {
        fetchAndEmit();
        refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (!disposed) fetchAndEmit();
        });
      },
      onCancel: () {
        disposed = true;
        refreshTimer?.cancel();
        if (!controller.isClosed) controller.close();
      },
    );

    return controller.stream;
  }

  /// Evaluate the booking status of an interval across granular 30-min slots.
  /// Returns: 'AVAILABLE', 'HELD', 'BOOKED', 'BLOCKED', 'PAST', 'EXCEEDS_CLOSING', or 'UNAVAILABLE'
  static String evaluateIntervalStatus({
    required List<VenueSlotModel> granularSlots,
    required String startTime,
    required int durationMinutes,
    required int closeMinutes,
  }) {
    final startMin = BookingTimeUtils.parseTimeToMinutes(startTime);
    final endMin = startMin + durationMinutes;

    if (endMin > closeMinutes) {
      return 'EXCEEDS_CLOSING';
    }

    bool hasHeld = false;
    bool hasBlocked = false;
    bool foundAnyCoveredSlot = false;

    for (final slot in granularSlots) {
      final slotStart = slot.startMinute > 0
          ? slot.startMinute
          : BookingTimeUtils.parseTimeToMinutes(slot.startTime);
      var slotEnd = slot.endMinute > 0
          ? slot.endMinute
          : BookingTimeUtils.parseTimeToMinutes(slot.endTime);
      if (slotEnd <= slotStart) {
        slotEnd = slotStart + slot.durationMinutes;
      }

      if (BookingTimeUtils.doIntervalsOverlap(startMin, endMin, slotStart, slotEnd)) {
        foundAnyCoveredSlot = true;
        final st = slot.status.toUpperCase();
        if (st == 'BOOKED') {
          return 'BOOKED';
        }
        if (st == 'PAST' || st == 'EXPIRED') {
          return 'PAST';
        }
        if (st == 'BLOCKED' || st == 'HOLIDAY') {
          hasBlocked = true;
        }
        if ((st == 'HELD' || st == 'TEMPORARILY_LOCKED') && !slot.isAvailable) {
          hasHeld = true;
        }
      }
    }

    if (!foundAnyCoveredSlot) {
      return 'UNAVAILABLE';
    }
    if (hasBlocked) {
      return 'BLOCKED';
    }
    if (hasHeld) {
      return 'HELD';
    }
    return 'AVAILABLE';
  }

  /// Creates a composite [VenueSlotModel] summing server-returned 30-min `pricePaise`
  /// when available, falling back to `court.calculatePricePaise` if no matching slots passed.
  static VenueSlotModel createCompositeSlot({
    required CourtModel court,
    required String venueId,
    required String dateStr,
    required String startTime,
    required int durationMinutes,
    List<VenueSlotModel>? serverSlots,
    int utcOffsetMinutes = BookingTimeUtils.defaultVenueUtcOffsetMinutes,
  }) {
    final startMin = BookingTimeUtils.parseTimeToMinutes(startTime);
    final endMin = startMin + durationMinutes;
    final endTime = BookingTimeUtils.formatMinutesToTime(endMin);
    final startMs = BookingTimeUtils.getTimestampMs(
      dateStr,
      startMin,
      utcOffsetMinutes: utcOffsetMinutes,
    );
    final endMs = BookingTimeUtils.getTimestampMs(
      dateStr,
      endMin,
      utcOffsetMinutes: utcOffsetMinutes,
    );

    int pricePaise = 0;
    if (serverSlots != null && serverSlots.isNotEmpty) {
      for (final slot in serverSlots) {
        final sStart = slot.startMinute > 0
            ? slot.startMinute
            : BookingTimeUtils.parseTimeToMinutes(slot.startTime);
        var sEnd = slot.endMinute > 0
            ? slot.endMinute
            : BookingTimeUtils.parseTimeToMinutes(slot.endTime);
        if (sEnd <= sStart) sEnd = sStart + slot.durationMinutes;
        if (BookingTimeUtils.doIntervalsOverlap(startMin, endMin, sStart, sEnd)) {
          pricePaise += slot.pricePaise;
        }
      }
    }
    if (pricePaise <= 0) {
      pricePaise = court.calculatePricePaise(durationMinutes);
    }

    final slotId = '${court.id}_${dateStr}_${startMin}_$endMin';

    return VenueSlotModel(
      id: slotId,
      courtId: court.id,
      venueId: venueId,
      date: dateStr,
      startTime: startTime,
      endTime: endTime,
      startMinute: startMin,
      endMinute: endMin,
      startTimestampMs: startMs,
      endTimestampMs: endMs,
      durationMinutes: durationMinutes,
      pricePaise: pricePaise,
      status: 'AVAILABLE',
    );
  }

  /// Merges two booking record lists by `bookingId` without dropping confirmed/held records.
  @visibleForTesting
  static List<Map<String, dynamic>> mergeBookingRecords({
    required List<Map<String, dynamic>> primaryBookings,
    required List<Map<String, dynamic>> secondaryBookings,
  }) {
    final Map<String, Map<String, dynamic>> byId = {};
    final List<Map<String, dynamic>> result = [];

    for (final b in secondaryBookings) {
      final id = (b['bookingId'] ?? b['id']) as String?;
      if (id != null && id.isNotEmpty) {
        byId[id] = b;
      } else {
        result.add(b);
      }
    }
    for (final b in primaryBookings) {
      final id = (b['bookingId'] ?? b['id']) as String?;
      if (id != null && id.isNotEmpty) {
        byId[id] = b;
      } else {
        result.add(b);
      }
    }
    result.addAll(byId.values);
    return result;
  }

  /// Local 30-min slot evaluation helper preserved for deterministic timezone/overlap unit tests.
  @visibleForTesting
  List<VenueSlotModel> generateGranularSlots({
    required String venueId,
    required CourtModel court,
    required String dateStr,
    required String operatingHours,
    required List<Map<String, dynamic>> activeBookings,
    int utcOffsetMinutes = BookingTimeUtils.defaultVenueUtcOffsetMinutes,
    List<String> closedDates = const [],
    List<Map<String, dynamic>> blockedIntervals = const [],
    bool isHoliday = false,
    DateTime? nowUtcOverride,
    int? serverClockSkewOverrideMs,
  }) {
    final opHours = BookingTimeUtils.parseOperatingHours(operatingHours);
    final effectiveSkew = serverClockSkewOverrideMs ?? _serverClockSkewMs;
    final nowUtc = nowUtcOverride ?? DateTime.now().toUtc();
    final nowMs = nowUtc.millisecondsSinceEpoch + effectiveSkew;
    final venueNow = BookingTimeUtils.getVenueLocalNow(
      nowUtc: nowUtc,
      utcOffsetMinutes: utcOffsetMinutes,
      serverClockSkewMs: effectiveSkew,
    );
    final venueTodayStr = BookingTimeUtils.formatDateYmd(venueNow);
    final venueCurrentMinutes = venueNow.hour * 60 + venueNow.minute;
    final bool isClosedHoliday = isHoliday || closedDates.contains(dateStr);

    final List<VenueSlotModel> list = [];
    for (int startMin = opHours.openMinutes; startMin < opHours.closeMinutes; startMin += 30) {
      final endMin = startMin + 30;
      final startStr = BookingTimeUtils.formatMinutesToTime(startMin);
      final endStr = BookingTimeUtils.formatMinutesToTime(endMin);
      final slotId = '${court.id}_${dateStr}_${startMin}_$endMin';
      final slotStartMs = BookingTimeUtils.getTimestampMs(
        dateStr,
        startMin,
        utcOffsetMinutes: utcOffsetMinutes,
      );
      final slotEndMs = BookingTimeUtils.getTimestampMs(
        dateStr,
        endMin,
        utcOffsetMinutes: utcOffsetMinutes,
      );

      String status = 'AVAILABLE';
      String? heldBy;
      int? holdExpires;

      if (isClosedHoliday) {
        status = 'BLOCKED';
      } else {
        for (final blk in blockedIntervals) {
          final blkCourtId = blk['courtId'] as String?;
          final blkDate = blk['date'] as String?;
          if ((blkCourtId == null || blkCourtId.isEmpty || blkCourtId == court.id) &&
              (blkDate == null || blkDate.isEmpty || blkDate == dateStr)) {
            final blkStartStr = blk['startTime'] as String?;
            final blkEndStr = blk['endTime'] as String?;
            if (blkStartStr != null && blkEndStr != null) {
              final blkStart = BookingTimeUtils.parseTimeToMinutes(blkStartStr);
              var blkEnd = BookingTimeUtils.parseTimeToMinutes(blkEndStr);
              if (blkEnd == 0 && blkStart > 0) blkEnd = 1440;
              if (BookingTimeUtils.doIntervalsOverlap(startMin, endMin, blkStart, blkEnd)) {
                status = 'BLOCKED';
                break;
              }
            }
          }
        }
      }

      for (final b in activeBookings) {
        final bStatus = (b['bookingStatus'] as String?)?.toUpperCase();
        if (bStatus == 'CANCELLED' ||
            bStatus == 'REFUNDED' ||
            bStatus == 'REFUND_PENDING' ||
            bStatus == 'CONFLICT_REFUND_PENDING' ||
            bStatus == 'PAYMENT_FAILED' ||
            bStatus == 'EXPIRED') {
          continue;
        }
        final bHoldExpires = (b['holdExpiresAt'] ?? b['holdExpiresAtMs'] as num?)?.toInt();
        int bStartMin = -1;
        int bEndMin = -1;
        if (b['startTime'] != null && b['endTime'] != null) {
          bStartMin = BookingTimeUtils.parseTimeToMinutes(b['startTime'] as String);
          bEndMin = BookingTimeUtils.parseTimeToMinutes(b['endTime'] as String);
          if (bEndMin <= bStartMin && b['durationMinutes'] != null) {
            bEndMin = bStartMin + (b['durationMinutes'] as num).toInt();
          }
        }
        final bSlotId = (b['slotId'] ?? b['id']) as String?;
        final legacyMatch = (bSlotId != null && (bSlotId == slotId || b['startTime'] == startStr));
        final intervalOverlaps = (bStartMin >= 0 && bEndMin > bStartMin)
            ? BookingTimeUtils.doIntervalsOverlap(startMin, endMin, bStartMin, bEndMin)
            : legacyMatch;

        if (intervalOverlaps || legacyMatch) {
          if (bStatus == 'CONFIRMED' || bStatus == 'COMPLETED') {
            status = 'BOOKED';
            heldBy = null;
            holdExpires = null;
            break;
          } else if (bStatus == 'BLOCKED') {
            status = 'BLOCKED';
            break;
          } else if (bStatus == 'HELD' || bStatus == 'TEMPORARILY_LOCKED') {
            if (bHoldExpires != null && nowMs < bHoldExpires) {
              status = 'HELD';
              heldBy = b['userId'] as String?;
              holdExpires = bHoldExpires;
            }
          }
        }
      }

      final isPastOrStarted = BookingTimeUtils.isSlotStartInPastOrInProgress(
        dateStr: dateStr,
        slotStartMinutes: startMin,
        venueTodayStr: venueTodayStr,
        venueCurrentMinutes: venueCurrentMinutes,
        slotStartTimestampMs: slotStartMs,
        nowMs: nowMs,
      );
      if (status != 'BOOKED' && status != 'BLOCKED' && isPastOrStarted) {
        status = 'PAST';
        heldBy = null;
        holdExpires = null;
      }

      list.add(
        VenueSlotModel(
          id: slotId,
          courtId: court.id,
          venueId: venueId,
          date: dateStr,
          startTime: startStr,
          endTime: endStr,
          startMinute: startMin,
          endMinute: endMin,
          startTimestampMs: slotStartMs,
          endTimestampMs: slotEndMs,
          durationMinutes: 30,
          pricePaise: BookingTimeUtils.calculateCourtPricePaise(
            hourlyRatePaise: court.hourlyRatePaise,
            durationMinutes: 30,
          ),
          status: status,
          heldByUserId: heldBy,
          holdExpiresAtMs: holdExpires,
        ),
      );
    }
    return list;
  }
}
