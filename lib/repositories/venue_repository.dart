import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../constants/app_assets.dart';
import '../models/venue_model.dart';
import '../services/booking_backend_service.dart';
import '../utils/booking_time_utils.dart';

class VenueRepository {
  static final VenueRepository _instance = VenueRepository._internal();
  factory VenueRepository() => _instance;
  VenueRepository._internal();

  FirebaseFirestore? _firestoreInstance;
  FirebaseFirestore? get _firestore {
    try {
      _firestoreInstance ??= FirebaseFirestore.instance;
      return _firestoreInstance;
    } catch (_) {
      return null;
    }
  }

  /// Default Seed Venues (Real venue structures for sports discovery)
  static final List<VenueModel> defaultVenues = [
    VenueModel(
      id: 'venue_sidsar_arena',
      name: 'Sports Arena Sidsar',
      address: 'Sidsar Road, Near Engineering College, Bhavnagar',
      city: 'Bhavnagar',
      latitude: 21.7235,
      longitude: 72.1319,
      rating: 4.8,
      reviewsCount: 142,
      supportedSports: ['Box Cricket', 'Pickleball', 'Badminton', 'Football'],
      imageAssets: [AppAssets.pickleballCourtsPng, AppAssets.ahmedabadPng],
      facilities: ['Floodlights', 'Free Parking', 'Changing Rooms', 'Drinking Water', 'Equipment Rental'],
      operatingHours: '06:00 AM - 11:00 PM',
      rules: ['Non-marking shoes compulsory for Badminton.', 'Report 10 mins before slot.'],
      cancellationPolicy: 'Full refund if cancelled 24 hours in advance. 50% refund between 12-24h.',
      startingPricePaise: 60000, // ₹600
      courts: const [
        CourtModel(
          id: 'court_sidsar_cricket_1',
          name: 'Box Cricket Arena 1',
          sportId: 'Box Cricket',
          capacity: 14,
          surfaceType: 'Synthetic Turf',
          hourlyRatePaise: 80000,
        ),
        CourtModel(
          id: 'court_sidsar_pickleball_1',
          name: 'Pro Pickleball Court A',
          sportId: 'Pickleball',
          capacity: 4,
          surfaceType: 'Acrylic Hard Court',
          hourlyRatePaise: 60000,
        ),
      ],
    ),
    VenueModel(
      id: 'venue_bhavnagar_club',
      name: 'Bhavnagar Sports Club',
      address: 'Jewel Circle, Waghawadi Road, Bhavnagar',
      city: 'Bhavnagar',
      latitude: 21.7580,
      longitude: 72.1465,
      rating: 4.6,
      reviewsCount: 88,
      supportedSports: ['Badminton', 'Tennis', 'Pickleball'],
      imageAssets: [AppAssets.aanganBadmintonPng, AppAssets.pickleballCourtsPng],
      facilities: ['Indoor AC', 'Shower Rooms', 'Café', 'Pro Shop', 'Valet Parking'],
      operatingHours: '05:30 AM - 10:30 PM',
      rules: ['Standard sports attire required.', 'No food on court floor.'],
      cancellationPolicy: 'Full refund up to 24h before start time.',
      startingPricePaise: 50000, // ₹500
      courts: const [
        CourtModel(
          id: 'court_bsc_badminton_1',
          name: 'Indoor Synthetic Court 1',
          sportId: 'Badminton',
          capacity: 4,
          surfaceType: 'Wooden Cushion + Mat',
          hourlyRatePaise: 50000,
        ),
        CourtModel(
          id: 'court_bsc_tennis_1',
          name: 'Championship Tennis Court',
          sportId: 'Tennis',
          capacity: 4,
          surfaceType: 'Clay',
          hourlyRatePaise: 90000,
        ),
      ],
    ),
    VenueModel(
      id: 'venue_victoria_turf',
      name: 'Victoria Park Turf',
      address: 'Near Victoria Park Gate, Bhavnagar',
      city: 'Bhavnagar',
      latitude: 21.7450,
      longitude: 72.1380,
      rating: 4.5,
      reviewsCount: 65,
      supportedSports: ['Football', 'Box Cricket'],
      imageAssets: [AppAssets.ahmedabadPng, AppAssets.pickleballCourtsPng],
      facilities: ['Floodlights', 'Parking', 'First Aid', 'Spectator Seating'],
      operatingHours: '06:00 AM - 11:30 PM',
      rules: ['Football studs permitted (molded only).'],
      cancellationPolicy: 'Full refund 24h prior. Non-refundable within 6 hours.',
      startingPricePaise: 100000, // ₹1000
      courts: const [
        CourtModel(
          id: 'court_vpt_football_1',
          name: '5v5 FIFA Turf',
          sportId: 'Football',
          capacity: 10,
          surfaceType: 'FIFA Grade 50mm Grass',
          hourlyRatePaise: 120000,
        ),
        CourtModel(
          id: 'court_vpt_cricket_1',
          name: 'Night Box Cricket Turf',
          sportId: 'Box Cricket',
          capacity: 12,
          surfaceType: 'Green Turf',
          hourlyRatePaise: 100000,
        ),
      ],
    ),
    VenueModel(
      id: 'venue_bodakdev_academy',
      name: 'Bodakdev Sports Academy',
      address: 'Sindhu Bhavan Road, Bodakdev, Ahmedabad',
      city: 'Ahmedabad',
      latitude: 23.0395,
      longitude: 72.5066,
      rating: 4.9,
      reviewsCount: 210,
      supportedSports: ['Pickleball', 'Badminton', 'Basketball'],
      imageAssets: [AppAssets.ahmedabadPng, AppAssets.aanganBadmintonPng],
      facilities: ['CCTV Security', 'Juice Bar', 'Coaching Available', 'AC Lounge'],
      operatingHours: '06:00 AM - 11:00 PM',
      rules: ['Clean non-marking footwear required.'],
      cancellationPolicy: 'Full refund if cancelled 24h prior.',
      startingPricePaise: 70000, // ₹700
      courts: const [
        CourtModel(
          id: 'court_bsa_pickleball_1',
          name: 'Center Court Pickleball',
          sportId: 'Pickleball',
          capacity: 4,
          surfaceType: 'Premium Acrylic',
          hourlyRatePaise: 70000,
        ),
      ],
    ),
  ];

  /// Helper to filter venues by selected sport and search query
  List<VenueModel> filterVenues(
    List<VenueModel> list, {
    String? selectedSport,
    String? searchQuery,
  }) {
    List<VenueModel> result = list;
    if (selectedSport != null && selectedSport.isNotEmpty && selectedSport != 'All') {
      result = result
          .where((v) => v.supportedSports.any(
              (s) => s.toLowerCase() == selectedSport.toLowerCase()))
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

  /// Get all venues as a Future with timeout and error handling
  Future<List<VenueModel>> getVenues({
    String? selectedSport,
    String? searchQuery,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    try {
      if (_firestore == null) {
        return filterVenues(defaultVenues, selectedSport: selectedSport, searchQuery: searchQuery);
      }
      final snapshot = await _firestore!
          .collection('venues')
          .get()
          .timeout(timeout);

      List<VenueModel> list = [];
      if (snapshot.docs.isNotEmpty) {
        list = snapshot.docs.map((doc) => VenueModel.fromFirestore(doc)).toList();
      } else {
        list = defaultVenues;
      }
      return filterVenues(list, selectedSport: selectedSport, searchQuery: searchQuery);
    } catch (e) {
      debugPrint('[VenueRepository] Error fetching venues: $e');
      return filterVenues(defaultVenues, selectedSport: selectedSport, searchQuery: searchQuery);
    }
  }

  /// Stream venues from Firestore or default list with timeout & graceful fallback
  Stream<List<VenueModel>> streamVenues({
    String? selectedSport,
    String? searchQuery,
    Duration timeout = const Duration(seconds: 3),
  }) {
    try {
      if (_firestore == null) {
        return Stream.value(
          filterVenues(defaultVenues, selectedSport: selectedSport, searchQuery: searchQuery),
        );
      }
      return _firestore!
          .collection('venues')
          .snapshots()
          .map<List<VenueModel>>((snapshot) {
            List<VenueModel> list = [];
            if (snapshot.docs.isNotEmpty) {
              list = snapshot.docs.map((doc) => VenueModel.fromFirestore(doc)).toList();
            } else {
              list = defaultVenues;
            }
            return filterVenues(list, selectedSport: selectedSport, searchQuery: searchQuery);
          })
          .timeout(
            timeout,
            onTimeout: (sink) {
              sink.add(filterVenues(defaultVenues, selectedSport: selectedSport, searchQuery: searchQuery));
            },
          )
          .handleError((err) {
            debugPrint('[VenueRepository] Error streaming venues: $err');
            return filterVenues(defaultVenues, selectedSport: selectedSport, searchQuery: searchQuery);
          });
    } catch (e) {
      debugPrint('[VenueRepository] Firebase unavailable, using default venues: $e');
      return Stream.value(
        filterVenues(defaultVenues, selectedSport: selectedSport, searchQuery: searchQuery),
      );
    }
  }

  /// Get venue by ID
  Future<VenueModel?> getVenueById(String venueId) async {
    try {
      if (_firestore != null) {
        final doc = await _firestore!.collection('venues').doc(venueId).get();
        if (doc.exists) {
          return VenueModel.fromFirestore(doc);
        }
      }
    } catch (e) {
      debugPrint('[VenueRepository] Error getting venue by ID: $e');
    }
    return defaultVenues.firstWhere((v) => v.id == venueId, orElse: () => defaultVenues.first);
  }

  /// Server clock skew (serverNowMs - localUtcNowMs) synced from backend availability calls
  int _serverClockSkewMs = 0;
  int get serverClockSkewMs => _serverClockSkewMs;

  /// Last known authoritative booking records keyed by "${venueId}_${courtId}_$dateStr"
  final Map<String, List<Map<String, dynamic>>> _cachedBackendBookings = {};
  final Map<String, bool> _cachedHolidayByKey = {};

  String _cacheKey(String venueId, String courtId, String dateStr) =>
      '${venueId}_${courtId}_$dateStr';

  /// Clear cached availability (useful for isolated tests or forced full reset)
  @visibleForTesting
  void clearAvailabilityCache() {
    _cachedBackendBookings.clear();
    _cachedHolidayByKey.clear();
    _serverClockSkewMs = 0;
  }

  /// Lookup venue operating hours by venueId
  String _resolveOperatingHours(String venueId, String? operatingHours) {
    if (operatingHours != null && operatingHours.trim().isNotEmpty) {
      return operatingHours;
    }
    for (final v in defaultVenues) {
      if (v.id == venueId) return v.operatingHours;
    }
    return '06:00 AM - 11:00 PM';
  }

  /// Lookup venue timezone UTC offset in minutes
  int _resolveUtcOffsetMinutes(String venueId, int? utcOffsetMinutes) {
    if (utcOffsetMinutes != null) return utcOffsetMinutes;
    for (final v in defaultVenues) {
      if (v.id == venueId) return v.utcOffsetMinutes;
    }
    return BookingTimeUtils.defaultVenueUtcOffsetMinutes;
  }

  /// Merge authoritative Firestore bookings with backend availability records without
  /// letting transient empty refreshes wipe out confirmed or held bookings.
  static List<Map<String, dynamic>> mergeBookingRecords({
    required List<Map<String, dynamic>> primaryBookings,
    required List<Map<String, dynamic>> secondaryBookings,
  }) {
    final Map<String, Map<String, dynamic>> byId = {};
    final List<Map<String, dynamic>> result = [];

    for (final b in secondaryBookings) {
      final id = b['bookingId'] as String?;
      if (id != null && id.isNotEmpty) {
        byId[id] = b;
      } else {
        result.add(b);
      }
    }

    for (final b in primaryBookings) {
      final id = b['bookingId'] as String?;
      if (id != null && id.isNotEmpty) {
        byId[id] = b; // Primary (live Firestore snapshot) overrides same bookingId
      } else {
        result.add(b);
      }
    }

    result.addAll(byId.values);
    return result;
  }

  /// Generate granular 30-minute slots between venue open and close times.
  /// Handles BOOKED, HELD/TEMPORARILY_LOCKED, BLOCKED, EXPIRED, PAST, and AVAILABLE cleanly
  /// in the venue's local timezone.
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
    final openMinutes = opHours.openMinutes;
    final closeMinutes = opHours.closeMinutes;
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

    for (int startMin = openMinutes; startMin < closeMinutes; startMin += 30) {
      final endMin = startMin + 30;
      final startStr = BookingTimeUtils.formatMinutesToTime(startMin);
      final endStr = BookingTimeUtils.formatMinutesToTime(endMin);
      final slotId = '${court.id}_${dateStr}_slot_$startMin';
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

      // 1. Check venue holiday or owner-configured blocked maintenance windows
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

      // 2. Check active bookings & temporary locks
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

        final bHoldExpires = (b['holdExpiresAt'] as num?)?.toInt();

        // Calculate start and end minutes of existing booking in venue local time
        int bStartMin = -1;
        int bEndMin = -1;
        if (b['startTime'] != null && b['endTime'] != null) {
          bStartMin = BookingTimeUtils.parseTimeToMinutes(b['startTime'] as String);
          bEndMin = BookingTimeUtils.parseTimeToMinutes(b['endTime'] as String);
          if (bEndMin == 0 && bStartMin > 0 && b['durationMinutes'] == null) {
            bEndMin = 1440;
          }
          if (bEndMin <= bStartMin && b['durationMinutes'] != null) {
            bEndMin = bStartMin + (b['durationMinutes'] as num).toInt();
          }
        } else if (b['startTimestamp'] != null && b['endTimestamp'] != null) {
          final bStartDt = BookingTimeUtils.getVenueLocalNow(
            nowUtc: DateTime.fromMillisecondsSinceEpoch(
              (b['startTimestamp'] as num).toInt(),
              isUtc: true,
            ),
            utcOffsetMinutes: utcOffsetMinutes,
          );
          final bEndDt = BookingTimeUtils.getVenueLocalNow(
            nowUtc: DateTime.fromMillisecondsSinceEpoch(
              (b['endTimestamp'] as num).toInt(),
              isUtc: true,
            ),
            utcOffsetMinutes: utcOffsetMinutes,
          );
          bStartMin = bStartDt.hour * 60 + bStartDt.minute;
          bEndMin = bEndDt.hour * 60 + bEndDt.minute;
          if (bEndMin <= bStartMin && (b['durationMinutes'] != null)) {
            bEndMin = bStartMin + (b['durationMinutes'] as num).toInt();
          }
        }

        final bSlotId = b['slotId'] as String?;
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

      // 3. Enforce past / already-started / in-progress exclusion in venue local timezone.
      // Confirmed/booked slots retain 'BOOKED' so they never flip back to available.
      final bool isPastOrStarted = BookingTimeUtils.isSlotStartInPastOrInProgress(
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

  /// Sync backend availability and update server clock skew + cache
  Future<List<Map<String, dynamic>>?> _fetchBackendBookings(
    String venueId,
    String courtId,
    String dateStr,
  ) async {
    final snapshot = await BookingBackendService().getAuthoritativeAvailability(
      venueId: venueId,
      courtId: courtId,
      date: dateStr,
    );
    if (snapshot == null || !snapshot.success) return null;

    if (snapshot.serverNowMs != null) {
      _serverClockSkewMs = snapshot.serverNowMs! - DateTime.now().toUtc().millisecondsSinceEpoch;
    }

    final key = _cacheKey(venueId, courtId, dateStr);
    _cachedBackendBookings[key] = snapshot.bookings;
    _cachedHolidayByKey[key] = snapshot.isHoliday;
    return snapshot.bookings;
  }

  /// Get slots as a Future with timeout and authoritative merging
  Future<List<VenueSlotModel>> getSlots({
    required String venueId,
    required CourtModel court,
    required String dateStr,
    String? operatingHours,
    int? utcOffsetMinutes,
    List<String> closedDates = const [],
    List<Map<String, dynamic>> blockedIntervals = const [],
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final effectiveOpHours = _resolveOperatingHours(venueId, operatingHours);
    final effectiveOffset = _resolveUtcOffsetMinutes(venueId, utcOffsetMinutes);
    final key = _cacheKey(venueId, court.id, dateStr);

    final List<Map<String, dynamic>> firestoreBookings = [];
    List<Map<String, dynamic>> backendBookings = _cachedBackendBookings[key] ?? [];

    // 1. Fetch from Firestore if available
    try {
      if (_firestore != null) {
        final snapshot = await _firestore!
            .collection('bookings')
            .where('venueId', isEqualTo: venueId)
            .where('courtId', isEqualTo: court.id)
            .where('bookingDate', isEqualTo: dateStr)
            .get()
            .timeout(timeout);

        for (final doc in snapshot.docs) {
          firestoreBookings.add(doc.data());
        }
      }
    } catch (e) {
      debugPrint('[VenueRepository] Error fetching Firestore bookings: $e');
    }

    // 2. Fetch authoritative backend bookings (in-memory / verified / holds)
    try {
      final fetched = await _fetchBackendBookings(venueId, court.id, dateStr);
      if (fetched != null) {
        backendBookings = fetched;
      }
    } catch (e) {
      debugPrint('[VenueRepository] Error fetching backend slot availability: $e');
    }

    final merged = mergeBookingRecords(
      primaryBookings: firestoreBookings,
      secondaryBookings: backendBookings,
    );

    return generateGranularSlots(
      venueId: venueId,
      court: court,
      dateStr: dateStr,
      operatingHours: effectiveOpHours,
      activeBookings: merged,
      utcOffsetMinutes: effectiveOffset,
      closedDates: closedDates,
      blockedIntervals: blockedIntervals,
      isHoliday: _cachedHolidayByKey[key] ?? false,
    );
  }

  /// Stream real-time time slots for a court and date (YYYY-MM-DD).
  /// Combines live Firestore snapshots with authoritative backend availability
  /// so booked slots never flicker or disappear, while refreshing hold expiries & past cutoffs.
  Stream<List<VenueSlotModel>> streamSlots({
    required String venueId,
    required CourtModel court,
    required String dateStr,
    String? operatingHours,
    int? utcOffsetMinutes,
    List<String> closedDates = const [],
    List<Map<String, dynamic>> blockedIntervals = const [],
    Duration timeout = const Duration(seconds: 3),
  }) {
    final effectiveOpHours = _resolveOperatingHours(venueId, operatingHours);
    final effectiveOffset = _resolveUtcOffsetMinutes(venueId, utcOffsetMinutes);
    final key = _cacheKey(venueId, court.id, dateStr);

    if (_firestore == null) {
      return Stream.fromFuture(
        getSlots(
          venueId: venueId,
          court: court,
          dateStr: dateStr,
          operatingHours: operatingHours,
          utcOffsetMinutes: effectiveOffset,
          closedDates: closedDates,
          blockedIntervals: blockedIntervals,
          timeout: timeout,
        ),
      );
    }

    late StreamController<List<VenueSlotModel>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? firestoreSub;
    Timer? periodicTimer;
    bool disposed = false;
    bool hasEmittedData = false;
    bool firestoreFailed = false;
    bool backendFailed = false;
    List<Map<String, dynamic>> latestFirestore = [];
    List<Map<String, dynamic>> latestBackend = _cachedBackendBookings[key] ?? [];

    void emitMerged() {
      if (disposed || controller.isClosed) return;
      final merged = mergeBookingRecords(
        primaryBookings: latestFirestore,
        secondaryBookings: latestBackend,
      );
      hasEmittedData = true;
      controller.add(
        generateGranularSlots(
          venueId: venueId,
          court: court,
          dateStr: dateStr,
          operatingHours: effectiveOpHours,
          activeBookings: merged,
          utcOffsetMinutes: effectiveOffset,
          closedDates: closedDates,
          blockedIntervals: blockedIntervals,
          isHoliday: _cachedHolidayByKey[key] ?? false,
        ),
      );
    }

    controller = StreamController<List<VenueSlotModel>>(
      onListen: () {
        // Trigger authoritative backend availability fetch immediately
        _fetchBackendBookings(venueId, court.id, dateStr).then((fetched) {
          if (disposed) return;
          if (fetched != null) {
            latestBackend = fetched;
            backendFailed = false;
            emitMerged();
          } else {
            backendFailed = true;
            if (firestoreFailed && !hasEmittedData && !controller.isClosed) {
              controller.addError(Exception('Unable to load slot availability from server.'));
            }
          }
        }).catchError((_) {
          backendFailed = true;
          if (firestoreFailed && !hasEmittedData && !disposed && !controller.isClosed) {
            controller.addError(Exception('Unable to load slot availability from server.'));
          }
        });

        try {
          firestoreSub = _firestore!
              .collection('bookings')
              .where('venueId', isEqualTo: venueId)
              .where('courtId', isEqualTo: court.id)
              .where('bookingDate', isEqualTo: dateStr)
              .snapshots()
              .listen(
            (snapshot) {
              firestoreFailed = false;
              latestFirestore = snapshot.docs.map((doc) => doc.data()).toList();
              emitMerged();
            },
            onError: (err) {
              debugPrint('[VenueRepository] Error streaming slots from Firestore: $err');
              firestoreFailed = true;
              if (latestBackend.isNotEmpty || !backendFailed) {
                if (hasEmittedData) emitMerged();
              } else if (!hasEmittedData && !disposed && !controller.isClosed) {
                controller.addError(err);
              }
            },
          );
        } catch (err) {
          debugPrint('[VenueRepository] Exception attaching Firestore slot stream: $err');
          firestoreFailed = true;
        }

        // Re-evaluate hold expiry & past-time cutoff every 30s without clearing booked slots
        periodicTimer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (!disposed && hasEmittedData) {
            emitMerged();
          }
        });
      },
      onCancel: () {
        disposed = true;
        firestoreSub?.cancel();
        periodicTimer?.cancel();
        if (!controller.isClosed) {
          controller.close();
        }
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
      final slotStart = BookingTimeUtils.parseTimeToMinutes(slot.startTime);
      var slotEnd = BookingTimeUtils.parseTimeToMinutes(slot.endTime);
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

  /// Create a composite VenueSlotModel representing the full requested interval
  static VenueSlotModel createCompositeSlot({
    required CourtModel court,
    required String venueId,
    required String dateStr,
    required String startTime,
    required int durationMinutes,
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
    final pricePaise = court.calculatePricePaise(durationMinutes);
    final slotId = '${court.id}_${dateStr}_${startMin}_${durationMinutes}m';

    return VenueSlotModel(
      id: slotId,
      courtId: court.id,
      venueId: venueId,
      date: dateStr,
      startTime: startTime,
      endTime: endTime,
      startTimestampMs: startMs,
      endTimestampMs: endMs,
      durationMinutes: durationMinutes,
      pricePaise: pricePaise,
      status: 'AVAILABLE',
    );
  }
}
