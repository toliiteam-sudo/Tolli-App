import '../constants/app_assets.dart';

/// Resolves a backend image key (`venue_sidsar_1`), local asset path, or HTTP(S) URL.
String resolveVenueImageSource(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') ||
      trimmed.startsWith('https://') ||
      trimmed.startsWith('assets/')) {
    return trimmed;
  }
  switch (trimmed.toLowerCase()) {
    case 'venue_sidsar_1':
      return AppAssets.pickleballCourtsPng;
    case 'venue_sidsar_2':
      return AppAssets.ahmedabadPng;
    case 'venue_bsc_1':
      return AppAssets.aanganBadmintonPng;
    case 'venue_bsc_2':
      return AppAssets.pickleballCourtsPng;
    case 'venue_vpt_1':
      return AppAssets.ahmedabadPng;
    case 'venue_vpt_2':
      return AppAssets.pickleballCourtsPng;
    case 'venue_bsa_1':
      return AppAssets.ahmedabadPng;
    case 'venue_bsa_2':
      return AppAssets.aanganBadmintonPng;
    default:
      return AppAssets.pickleballCourtsPng;
  }
}

bool isVenueNetworkImage(String source) =>
    source.startsWith('http://') || source.startsWith('https://');

class CourtModel {
  final String id;
  final String venueId;
  final String name;
  final String sportId;
  final int capacity;
  final String surfaceType;
  final int hourlyRatePaise;
  final bool isActive;
  final int minBookingMinutes;
  final List<Map<String, dynamic>>? pricingPeriods;

  const CourtModel({
    required this.id,
    this.venueId = '',
    required this.name,
    required this.sportId,
    required this.capacity,
    required this.surfaceType,
    required this.hourlyRatePaise,
    this.isActive = true,
    this.minBookingMinutes = 30,
    this.pricingPeriods,
  });

  int calculatePricePaise(int durationMinutes) {
    if (durationMinutes <= 0 || hourlyRatePaise <= 0) return 0;
    return ((hourlyRatePaise * durationMinutes) / 60.0).round();
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'venueId': venueId,
      'name': name,
      'sportId': sportId,
      'sportName': sportId,
      'capacity': capacity,
      'surfaceType': surfaceType,
      'hourlyRatePaise': hourlyRatePaise,
      'isActive': isActive,
      'minBookingMinutes': minBookingMinutes,
      if (pricingPeriods != null) 'pricingPeriods': pricingPeriods,
    };
  }

  factory CourtModel.fromMap(Map<String, dynamic> map) {
    final rawPeriods = map['pricingPeriods'];
    final periods = rawPeriods is List
        ? rawPeriods
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : null;

    return CourtModel(
      id: (map['id'] ?? '').toString(),
      venueId: (map['venueId'] ?? map['venue_id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      sportId: (map['sportId'] ?? map['sportName'] ?? map['sport_name'] ?? '').toString(),
      capacity: (map['capacity'] as num?)?.toInt() ?? 10,
      surfaceType: (map['surfaceType'] ?? map['surface_type'] ?? 'Turf').toString(),
      hourlyRatePaise:
          (map['hourlyRatePaise'] ?? map['hourly_rate_paise'] as num?)?.toInt() ?? 60000,
      isActive: map['isActive'] ?? (map['is_active'] == 1 || map['is_active'] == null),
      minBookingMinutes:
          (map['minBookingMinutes'] ?? map['min_booking_minutes'] as num?)?.toInt() ?? 30,
      pricingPeriods: periods,
    );
  }
}

class VenueSlotModel {
  final String id;
  final String courtId;
  final String venueId;
  final String date; // YYYY-MM-DD
  final String startTime;
  final String endTime;
  final int startMinute;
  final int endMinute;
  final int startTimestampMs;
  final int endTimestampMs;
  final int durationMinutes;
  final int pricePaise;
  final String status; // 'AVAILABLE', 'HELD', 'BOOKED', 'BLOCKED', 'HOLIDAY', 'PAST'
  final bool? serverIsAvailable;
  final String? reason;
  final String? heldByUserId;
  final int? holdExpiresAtMs;

  const VenueSlotModel({
    required this.id,
    required this.courtId,
    required this.venueId,
    required this.date,
    required this.startTime,
    required this.endTime,
    this.startMinute = 0,
    this.endMinute = 0,
    required this.startTimestampMs,
    required this.endTimestampMs,
    required this.durationMinutes,
    required this.pricePaise,
    this.status = 'AVAILABLE',
    this.serverIsAvailable,
    this.reason,
    this.heldByUserId,
    this.holdExpiresAtMs,
  });

  bool get isAvailable {
    if (serverIsAvailable != null) return serverIsAvailable!;
    return isAvailableAt(DateTime.now().millisecondsSinceEpoch);
  }

  bool isAvailableAt(int nowMs) {
    final st = status.toUpperCase();
    if (st == 'BOOKED' ||
        st == 'PAST' ||
        st == 'EXPIRED' ||
        st == 'UNAVAILABLE' ||
        st == 'BLOCKED' ||
        st == 'HOLIDAY') {
      return false;
    }
    if ((st == 'HELD' || st == 'TEMPORARILY_LOCKED')) {
      if (holdExpiresAtMs == null || nowMs < holdExpiresAtMs!) {
        return false;
      }
    }
    if (endTimestampMs > 0 && endTimestampMs <= nowMs) {
      return false;
    }
    return true;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'slotId': id,
      'courtId': courtId,
      'venueId': venueId,
      'date': date,
      'startTime': startTime,
      'endTime': endTime,
      'startMinute': startMinute,
      'endMinute': endMinute,
      'startTimestampMs': startTimestampMs,
      'endTimestampMs': endTimestampMs,
      'durationMinutes': durationMinutes,
      'pricePaise': pricePaise,
      'status': status,
      if (serverIsAvailable != null) 'isAvailable': serverIsAvailable,
      if (reason != null) 'reason': reason,
      'heldByUserId': heldByUserId,
      'holdExpiresAtMs': holdExpiresAtMs,
    };
  }

  factory VenueSlotModel.fromMap(
    Map<String, dynamic> map, {
    String? fallbackCourtId,
    String? fallbackVenueId,
    String? fallbackDate,
  }) {
    final startMin = (map['startMinute'] as num?)?.toInt() ?? 0;
    final endMin = (map['endMinute'] as num?)?.toInt() ?? 0;
    final parsedDuration = (map['durationMinutes'] as num?)?.toInt() ??
        ((endMin > startMin) ? (endMin - startMin) : 30);

    return VenueSlotModel(
      id: (map['id'] ?? map['slotId'] ?? '').toString(),
      courtId: (map['courtId'] ?? fallbackCourtId ?? '').toString(),
      venueId: (map['venueId'] ?? fallbackVenueId ?? '').toString(),
      date: (map['date'] ?? fallbackDate ?? '').toString(),
      startTime: (map['startTime'] ?? '').toString(),
      endTime: (map['endTime'] ?? '').toString(),
      startMinute: startMin,
      endMinute: endMin,
      startTimestampMs:
          (map['startTimestampMs'] ?? map['start_timestamp_ms'] as num?)?.toInt() ?? 0,
      endTimestampMs:
          (map['endTimestampMs'] ?? map['end_timestamp_ms'] as num?)?.toInt() ?? 0,
      durationMinutes: parsedDuration,
      pricePaise: (map['pricePaise'] ?? map['price_paise'] as num?)?.toInt() ?? 60000,
      status: (map['status'] ?? 'AVAILABLE').toString(),
      serverIsAvailable: map['isAvailable'] is bool ? map['isAvailable'] as bool : null,
      reason: map['reason']?.toString(),
      heldByUserId: map['heldByUserId']?.toString(),
      holdExpiresAtMs:
          (map['holdExpiresAtMs'] ?? map['hold_expires_at_ms'] as num?)?.toInt(),
    );
  }
}

class VenueModel {
  final String id;
  final String name;
  final String address;
  final String city;
  final double latitude;
  final double longitude;
  final double? distanceKm;
  final double rating;
  final int reviewsCount;
  final List<String> supportedSports;
  final List<String> imageAssets;
  final List<String> facilities;
  final String operatingHours;
  final int openMinute;
  final int closeMinute;
  final List<String> rules;
  final String cancellationPolicy;
  final int startingPricePaise;
  final List<CourtModel> courts;
  final String timezone;
  final int utcOffsetMinutes;
  final bool isPopular;
  final List<String> closedDates;
  final List<Map<String, dynamic>> blockedIntervals;

  const VenueModel({
    required this.id,
    required this.name,
    required this.address,
    required this.city,
    required this.latitude,
    required this.longitude,
    this.distanceKm,
    required this.rating,
    required this.reviewsCount,
    required this.supportedSports,
    required this.imageAssets,
    required this.facilities,
    required this.operatingHours,
    this.openMinute = 360,
    this.closeMinute = 1380,
    required this.rules,
    required this.cancellationPolicy,
    required this.startingPricePaise,
    required this.courts,
    this.timezone = 'Asia/Kolkata',
    this.utcOffsetMinutes = 330,
    this.isPopular = false,
    this.closedDates = const [],
    this.blockedIntervals = const [],
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'city': city,
      'latitude': latitude,
      'longitude': longitude,
      if (distanceKm != null) 'distanceKm': distanceKm,
      'rating': rating,
      'reviewsCount': reviewsCount,
      'supportedSports': supportedSports,
      'imageAssets': imageAssets,
      'imageUrls': imageAssets,
      'facilities': facilities,
      'operatingHours': operatingHours,
      'openMinute': openMinute,
      'closeMinute': closeMinute,
      'rules': rules,
      'cancellationPolicy': cancellationPolicy,
      'startingPricePaise': startingPricePaise,
      'courts': courts.map((c) => c.toMap()).toList(),
      'timezone': timezone,
      'utcOffsetMinutes': utcOffsetMinutes,
      'isPopular': isPopular,
      'closedDates': closedDates,
      'blockedIntervals': blockedIntervals,
    };
  }

  factory VenueModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    final rawImages = map['imageUrls'] ?? map['imageAssets'] ?? map['image_urls'];
    final resolvedImages = rawImages is List
        ? rawImages
            .map((e) => resolveVenueImageSource(e.toString()))
            .where((s) => s.isNotEmpty)
            .toList()
        : <String>[];

    final rawSports = map['supportedSports'] ?? map['supported_sports'];
    final sports = rawSports is List
        ? rawSports.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : <String>['Box Cricket'];

    final rawFacilities = map['facilities'];
    final facilities = rawFacilities is List
        ? rawFacilities.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : <String>[];

    final rawRules = map['rules'];
    final rules = rawRules is List
        ? rawRules.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : <String>[];

    return VenueModel(
      id: (docId ?? map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      address: (map['address'] ?? '').toString(),
      city: (map['city'] ?? 'Bhavnagar').toString(),
      latitude: (map['latitude'] as num?)?.toDouble() ?? 21.7645,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 72.1519,
      distanceKm: (map['distanceKm'] as num?)?.toDouble(),
      rating: (map['rating'] as num?)?.toDouble() ?? 4.5,
      reviewsCount: (map['reviewsCount'] ?? map['reviews_count'] as num?)?.toInt() ?? 50,
      supportedSports: sports,
      imageAssets: resolvedImages,
      facilities: facilities,
      operatingHours:
          (map['operatingHours'] ?? map['operating_hours'] ?? '06:00 AM - 11:00 PM').toString(),
      openMinute: (map['openMinute'] ?? map['open_minute'] as num?)?.toInt() ?? 360,
      closeMinute: (map['closeMinute'] ?? map['close_minute'] as num?)?.toInt() ?? 1380,
      rules: rules,
      cancellationPolicy: (map['cancellationPolicy'] ??
              map['cancellation_policy'] ??
              '100% refund if cancelled 24+ hours prior, 50% refund between 12-24 hours, no refund under 12 hours.')
          .toString(),
      startingPricePaise:
          (map['startingPricePaise'] ?? map['starting_price_paise'] as num?)?.toInt() ?? 60000,
      courts: (map['courts'] as List?)
              ?.whereType<Map>()
              .map((c) => CourtModel.fromMap(Map<String, dynamic>.from(c)))
              .toList() ??
          const [],
      timezone: (map['timezone'] ?? 'Asia/Kolkata').toString(),
      utcOffsetMinutes:
          (map['utcOffsetMinutes'] ?? map['utc_offset_minutes'] as num?)?.toInt() ?? 330,
      isPopular: map['isPopular'] == true || map['is_popular'] == 1,
      closedDates: (map['closedDates'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      blockedIntervals: (map['blockedIntervals'] as List?)
              ?.whereType<Map>()
              .map((b) => Map<String, dynamic>.from(b))
              .toList() ??
          const [],
    );
  }
}
