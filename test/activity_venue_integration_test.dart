import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tolii/models/activity_model.dart';
import 'package:tolii/models/booking_model.dart';
import 'package:tolii/models/venue_model.dart';
import 'package:tolii/modules/activities/utils/activity_venue_matcher.dart';
import 'package:tolii/modules/outings/models/outing_models.dart';
import 'package:tolii/widgets/booked_venue_summary_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  BookingModel makeBooking({
    String bookingId = 'bk_1',
    String userId = 'u_me',
    String sportName = 'Football',
    BookingStatus status = BookingStatus.confirmed,
    String paymentStatus = 'PAID',
    String? createdGameId,
    DateTime? endTimeOverride,
  }) {
    final now = DateTime.now();
    final futureStart = now.add(const Duration(hours: 4));
    final futureEnd = endTimeOverride ?? futureStart.add(const Duration(hours: 1));
    final dateStr =
        '${futureStart.year}-${futureStart.month.toString().padLeft(2, '0')}-${futureStart.day.toString().padLeft(2, '0')}';

    return BookingModel(
      bookingId: bookingId,
      userId: userId,
      venueId: 'v_1',
      venueName: 'Sidsar Arena',
      venueAddress: 'Sidsar Road, Bhavnagar',
      venueImageAsset: '',
      courtId: 'c_1',
      courtName: 'Turf A',
      slotId: 'slot_1',
      sportId: 'sp_1',
      sportName: sportName,
      bookingDate: dateStr,
      startTime: '7:00 PM',
      endTime: '8:00 PM',
      startTimestamp: futureStart.millisecondsSinceEpoch,
      endTimestamp: futureEnd.millisecondsSinceEpoch,
      durationMinutes: 60,
      amountPaise: 100000,
      discountPaise: 0,
      feePaise: 0,
      finalAmountPaise: 100000,
      bookingStatus: status,
      paymentStatus: paymentStatus,
      cancellationPolicySnapshot: 'Standard policy',
      createdGameId: createdGameId,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('Smart Create Activity & Venue Booking Integration', () {
    test('1. Maps activity categories to the correct venue target mode', () {
      expect(
        ActivityVenueMatcher.resolveTargetMode('Football', SportCategory.football),
        VenueTargetMode.sports,
      );
      expect(
        ActivityVenueMatcher.resolveTargetMode('Coffee Meetup', SportCategory.cafeHangout),
        VenueTargetMode.cafes,
      );
      expect(
        ActivityVenueMatcher.resolveTargetMode('Cafés', SportCategory.cafeHangout),
        VenueTargetMode.cafes,
      );
      expect(
        ActivityVenueMatcher.resolveTargetMode('Morning Walk', SportCategory.walking),
        VenueTargetMode.outings,
      );
      expect(
        ActivityVenueMatcher.resolveTargetMode('Photography Walk', SportCategory.photography),
        VenueTargetMode.outings,
      );
      expect(
        ActivityVenueMatcher.resolveTargetMode('Music Jamming', SportCategory.dance),
        VenueTargetMode.outings,
      );
    });

    test('2. Filters sports venues using structured supportedSports and courts', () {
      const venues = [
        VenueModel(
          id: 'v_fb',
          name: 'Turf Park',
          address: 'Main Rd',
          city: 'Bhavnagar',
          latitude: 21.76,
          longitude: 72.15,
          rating: 4.7,
          reviewsCount: 50,
          distanceKm: 1.2,
          imageAssets: [],
          supportedSports: ['Football', 'Box Cricket'],
          facilities: [],
          startingPricePaise: 80000,
          operatingHours: '6:00 AM - 11:00 PM',
          rules: [],
          cancellationPolicy: 'Standard',
          courts: [],
        ),
        VenueModel(
          id: 'v_bm',
          name: 'Shuttle Hall',
          address: 'Park Rd',
          city: 'Bhavnagar',
          latitude: 21.77,
          longitude: 72.16,
          rating: 4.5,
          reviewsCount: 30,
          distanceKm: 2.1,
          imageAssets: [],
          supportedSports: ['Badminton'],
          facilities: [],
          startingPricePaise: 50000,
          operatingHours: '6:00 AM - 10:00 PM',
          rules: [],
          cancellationPolicy: 'Standard',
          courts: [],
        ),
      ];

      final football = ActivityVenueMatcher.filterSportsVenues(venues, sportFilter: 'Football');
      expect(football.map((v) => v.id), ['v_fb']);

      final badminton = ActivityVenueMatcher.filterSportsVenues(venues, sportFilter: 'Badminton');
      expect(badminton.map((v) => v.id), ['v_bm']);
    });

    test('3. Filters outing locations for Walking by category and thingsToDo', () {
      const outings = [
        OutingPlaceModel(
          id: 'o_park',
          name: 'Victoria Park Trail',
          category: 'Parks',
          city: 'Bhavnagar',
          address: 'Victoria Park',
          latitude: 21.75,
          longitude: 72.14,
          thingsToDo: ['Morning Walk', 'Nature Trail'],
        ),
        OutingPlaceModel(
          id: 'o_jam',
          name: 'Hilltop Sunset Jam',
          category: 'Music & Jam',
          city: 'Bhavnagar',
          address: 'Takhteshwar',
          latitude: 21.76,
          longitude: 72.15,
          thingsToDo: ['Acoustic Jam', 'Sunset'],
        ),
      ];

      final walking = ActivityVenueMatcher.filterOutings(outings, outingFilter: 'walk');
      expect(walking.map((o) => o.id), ['o_park']);
    });

    test('4. Strictly validates confirmed booking eligibility', () {
      final valid = makeBooking();
      expect(
        ActivityVenueMatcher.isEligibleConfirmedBooking(valid, currentUserId: 'u_me'),
        isTrue,
      );

      expect(
        ActivityVenueMatcher.isEligibleConfirmedBooking(
          makeBooking(userId: 'u_other'),
          currentUserId: 'u_me',
        ),
        isFalse,
      );

      expect(
        ActivityVenueMatcher.isEligibleConfirmedBooking(
          makeBooking(status: BookingStatus.cancelled),
          currentUserId: 'u_me',
        ),
        isFalse,
      );

      expect(
        ActivityVenueMatcher.isEligibleConfirmedBooking(
          makeBooking(paymentStatus: 'PENDING'),
          currentUserId: 'u_me',
        ),
        isFalse,
      );

      expect(
        ActivityVenueMatcher.isEligibleConfirmedBooking(
          makeBooking(createdGameId: 'act_existing'),
          currentUserId: 'u_me',
        ),
        isFalse,
      );

      expect(
        ActivityVenueMatcher.isEligibleConfirmedBooking(
          makeBooking(endTimeOverride: DateTime.now().subtract(const Duration(minutes: 5))),
          currentUserId: 'u_me',
        ),
        isFalse,
      );
    });

    test('5. Checks booking compatibility when changing activity category', () {
      final footballBooking = makeBooking(sportName: 'Football');
      expect(
        ActivityVenueMatcher.isBookingCompatibleWithActivity(
          footballBooking,
          'Football',
          SportCategory.football,
        ),
        isTrue,
      );
      expect(
        ActivityVenueMatcher.isBookingCompatibleWithActivity(
          footballBooking,
          'Badminton',
          SportCategory.badminton,
        ),
        isFalse,
      );
      expect(
        ActivityVenueMatcher.isBookingCompatibleWithActivity(
          footballBooking,
          'Coffee Meetup',
          SportCategory.cafeHangout,
        ),
        isFalse,
      );
    });

    testWidgets('6. BookedVenueSummaryCard displays confirmed details, lock badge, and remove callback',
        (WidgetTester tester) async {
      bool removed = false;
      final booking = makeBooking();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BookedVenueSummaryCard(
              booking: booking,
              onRemove: () => removed = true,
            ),
          ),
        ),
      );

      expect(find.text('Confirmed Booking'), findsOneWidget);
      expect(find.text('Locked'), findsOneWidget);
      expect(find.text('Sidsar Arena'), findsOneWidget);
      expect(find.text('Court: Turf A'), findsOneWidget);
      expect(
        find.text('Date and time are automatically set from your confirmed venue booking.'),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(removed, isTrue);
    });
  });
}
