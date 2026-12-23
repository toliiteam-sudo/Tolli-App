import '../../../models/activity_model.dart';
import '../../../models/booking_model.dart';
import '../../../models/venue_model.dart';
import '../../cafes/models/cafe_models.dart';
import '../../outings/models/outing_models.dart';

enum VenueTargetMode {
  sports,
  cafes,
  outings,
}

/// Centralized, metadata-driven mapping from selected activity category/title
/// to compatible venues, cafés, outings, and confirmed bookings.
class ActivityVenueMatcher {
  ActivityVenueMatcher._();

  static const Set<String> _paidStatuses = {
    'PAID',
    'CAPTURED',
    'COMPLETED',
    'VERIFIED',
    'SUCCESS',
  };

  /// Determines whether an activity targets sports venues, cafés, or outing locations.
  static VenueTargetMode resolveTargetMode(
    String activityTitle,
    SportCategory category,
  ) {
    final t = activityTitle.trim().toLowerCase();

    if (t.contains('cafe') ||
        t.contains('café') ||
        t.contains('coffee') ||
        t.contains('tea') ||
        t.contains('dessert') ||
        t.contains('bakery')) {
      return VenueTargetMode.cafes;
    }

    if (t.contains('outing') ||
        t.contains('walk') ||
        t.contains('run') ||
        t.contains('jog') ||
        t.contains('cycl') ||
        t.contains('photo') ||
        t.contains('music') ||
        t.contains('jam') ||
        t.contains('sing') ||
        t.contains('dance') ||
        t.contains('hike') ||
        t.contains('trek') ||
        t.contains('sunset') ||
        t.contains('park') ||
        t.contains('beach') ||
        t.contains('hangout') ||
        t.contains('explore') ||
        t.contains('creative') ||
        t.contains('movie') ||
        t.contains('shopping')) {
      return VenueTargetMode.outings;
    }

    switch (category) {
      case SportCategory.cafeHangout:
        return VenueTargetMode.cafes;
      case SportCategory.running:
      case SportCategory.cycling:
      case SportCategory.hiking:
      case SportCategory.walking:
      case SportCategory.photography:
      case SportCategory.movie:
      case SportCategory.dance:
      case SportCategory.shopping:
      case SportCategory.yoga:
        return VenueTargetMode.outings;
      case SportCategory.boxCricket:
      case SportCategory.pickleball:
      case SportCategory.football:
      case SportCategory.badminton:
      case SportCategory.basketball:
      case SportCategory.volleyball:
      case SportCategory.tableTennis:
      case SportCategory.gym:
      case SportCategory.gaming:
        return VenueTargetMode.sports;
    }
  }

  /// Extracts a normalized sport filter label for structured venue matching, or null for all sports.
  static String? resolveSportFilter(String activityTitle, SportCategory category) {
    final t = activityTitle.trim().toLowerCase();
    if (t.contains('box cricket')) return 'Box Cricket';
    if (t.contains('cricket')) return 'Cricket';
    if (t.contains('football') || t.contains('soccer')) return 'Football';
    if (t.contains('badminton')) return 'Badminton';
    if (t.contains('pickleball')) return 'Pickleball';
    if (t.contains('basketball')) return 'Basketball';
    if (t.contains('tennis') && !t.contains('table')) return 'Tennis';
    if (t.contains('table tennis')) return 'Table Tennis';
    if (t.contains('volleyball')) return 'Volleyball';

    switch (category) {
      case SportCategory.boxCricket:
        return 'Box Cricket';
      case SportCategory.football:
        return 'Football';
      case SportCategory.badminton:
        return 'Badminton';
      case SportCategory.pickleball:
        return 'Pickleball';
      case SportCategory.basketball:
        return 'Basketball';
      case SportCategory.volleyball:
        return 'Volleyball';
      case SportCategory.tableTennis:
        return 'Table Tennis';
      default:
        return null;
    }
  }

  /// Extracts a structured outing category/tag keyword, or null for all outings.
  static String? resolveOutingFilter(String activityTitle) {
    final t = activityTitle.trim().toLowerCase();
    if (t.contains('walk')) return 'walk';
    if (t.contains('run') || t.contains('jog')) return 'run';
    if (t.contains('cycl')) return 'cycl';
    if (t.contains('photo')) return 'photo';
    if (t.contains('music') || t.contains('jam') || t.contains('sing')) return 'music';
    if (t.contains('sunset')) return 'sunset';
    if (t.contains('beach')) return 'beach';
    if (t.contains('park') || t.contains('garden')) return 'park';
    if (t.contains('hike') || t.contains('trek')) return 'nature';
    return null;
  }

  /// Filters sports venues strictly by structured `supportedSports` and `courts[].sportId`.
  static List<VenueModel> filterSportsVenues(
    List<VenueModel> venues, {
    String? sportFilter,
  }) {
    if (sportFilter == null || sportFilter.trim().isEmpty || sportFilter == 'All') {
      return venues;
    }
    final target = sportFilter.trim().toLowerCase();
    return venues.where((venue) {
      final supportsInList = venue.supportedSports.any((s) {
        final normalized = s.trim().toLowerCase();
        return normalized == target ||
            normalized.contains(target) ||
            (target == 'cricket' && normalized.contains('cricket'));
      });
      if (supportsInList) return true;
      return venue.courts.any((c) {
        final normalized = c.sportId.trim().toLowerCase();
        return normalized == target || normalized.contains(target);
      });
    }).toList();
  }

  /// Filters cafés (excludes non-café items by construction).
  static List<CafeModel> filterCafes(List<CafeModel> cafes, {String? query}) {
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return cafes;
    return cafes.where((c) {
      return c.name.toLowerCase().contains(q) ||
          c.address.toLowerCase().contains(q) ||
          c.city.toLowerCase().contains(q) ||
          c.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  /// Filters outings strictly by structured `category`, `thingsToDo`, and `facilities`.
  static List<OutingPlaceModel> filterOutings(
    List<OutingPlaceModel> outings, {
    String? outingFilter,
    String? query,
  }) {
    final f = outingFilter?.trim().toLowerCase() ?? '';
    final q = query?.trim().toLowerCase() ?? '';
    return outings.where((o) {
      final cat = o.category.toLowerCase();
      final matchesFilter = f.isEmpty ||
          cat.contains(f) ||
          o.thingsToDo.any((t) => t.toLowerCase().contains(f)) ||
          (f == 'walk' && (cat.contains('park') || cat.contains('garden') || cat.contains('lake')));
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return o.name.toLowerCase().contains(q) ||
          o.address.toLowerCase().contains(q) ||
          o.city.toLowerCase().contains(q) ||
          cat.contains(q) ||
          o.thingsToDo.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  /// Strict eligibility check for attaching a confirmed sports booking to an activity.
  static bool isEligibleConfirmedBooking(
    BookingModel booking, {
    required String currentUserId,
    Set<String> alreadyLinkedBookingIds = const {},
    DateTime? nowOverride,
  }) {
    if (currentUserId.isEmpty || booking.userId != currentUserId) return false;
    if (booking.bookingStatus != BookingStatus.confirmed) return false;

    final payStatus = booking.paymentStatus.trim().toUpperCase();
    if (!_paidStatuses.contains(payStatus)) return false;

    if (booking.venueId.trim().isEmpty ||
        booking.courtId.trim().isEmpty ||
        booking.bookingDate.trim().isEmpty ||
        booking.startTime.trim().isEmpty ||
        booking.endTime.trim().isEmpty) {
      return false;
    }

    if (booking.createdGameId != null && booking.createdGameId!.trim().isNotEmpty) {
      return false;
    }
    if (alreadyLinkedBookingIds.contains(booking.bookingId)) {
      return false;
    }

    final now = nowOverride ?? DateTime.now();
    if (booking.endTimestamp > 0) {
      return booking.endTimestamp > now.millisecondsSinceEpoch;
    }
    final parsedDate = DateTime.tryParse(booking.bookingDate);
    if (parsedDate == null) return false;
    final today = DateTime(now.year, now.month, now.day);
    final bookingDay = DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
    return !bookingDay.isBefore(today);
  }

  /// Checks whether an existing booking matches the currently selected activity sport.
  static bool isBookingCompatibleWithActivity(
    BookingModel booking,
    String activityTitle,
    SportCategory category,
  ) {
    final mode = resolveTargetMode(activityTitle, category);
    if (mode != VenueTargetMode.sports) return false;
    final sportFilter = resolveSportFilter(activityTitle, category);
    if (sportFilter == null) return true;
    final target = sportFilter.toLowerCase();
    final bookingSport = booking.sportName.trim().toLowerCase();
    if (bookingSport.isEmpty) return true;
    return bookingSport == target ||
        bookingSport.contains(target) ||
        target.contains(bookingSport) ||
        (target.contains('cricket') && bookingSport.contains('cricket'));
  }

  /// Friendly label for the target venue type.
  static String venueSectionLabel(VenueTargetMode mode, {String? sportFilter}) {
    switch (mode) {
      case VenueTargetMode.sports:
        return sportFilter != null ? '$sportFilter venues' : 'Sports venues';
      case VenueTargetMode.cafes:
        return 'Cafés';
      case VenueTargetMode.outings:
        return 'Outing destinations';
    }
  }
}
