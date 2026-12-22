import 'package:flutter_test/flutter_test.dart';
import 'package:tolii/models/venue_model.dart';
import 'package:tolii/repositories/venue_repository.dart';
import 'package:tolii/utils/booking_time_utils.dart';

void main() {
  group('TOLII Venue Slot Booking Logic & Bug Fix Tests', () {
    final repo = VenueRepository();
    const court = CourtModel(
      id: 'court_test_1',
      name: 'Box Cricket Arena 1',
      sportId: 'Box Cricket',
      capacity: 10,
      surfaceType: 'Turf',
      hourlyRatePaise: 80000,
      minBookingMinutes: 30,
    );

    test('1. Past time slots are evaluated as PAST and isAvailable is false', () {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final pastSlot = VenueSlotModel(
        id: 'slot_past',
        courtId: court.id,
        venueId: 'venue_1',
        date: '2026-11-21',
        startTime: '06:00 AM',
        endTime: '06:30 AM',
        startTimestampMs: nowMs - 3600000, // 1 hour ago
        endTimestampMs: nowMs - 1800000,
        durationMinutes: 30,
        pricePaise: 40000,
        status: 'PAST',
      );

      expect(pastSlot.isAvailable, false);
      expect(pastSlot.status, 'PAST');
    });

    test('2. Confirmed booked slot is permanently BOOKED and not available', () {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final bookedSlot = VenueSlotModel(
        id: 'slot_booked',
        courtId: court.id,
        venueId: 'venue_1',
        date: '2026-11-21',
        startTime: '08:00 PM',
        endTime: '09:00 PM',
        startTimestampMs: nowMs + 3600000,
        endTimestampMs: nowMs + 7200000,
        durationMinutes: 60,
        pricePaise: 80000,
        status: 'BOOKED',
      );

      expect(bookedSlot.isAvailable, false);
      expect(bookedSlot.status, 'BOOKED');
    });

    test('3. evaluateIntervalStatus correctly flags BOOKED overlapping intervals', () {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final granularSlots = [
        VenueSlotModel(
          id: 's1',
          courtId: court.id,
          venueId: 'venue_1',
          date: '2026-11-21',
          startTime: '07:00 PM',
          endTime: '07:30 PM',
          startTimestampMs: nowMs + 3600000,
          endTimestampMs: nowMs + 5400000,
          durationMinutes: 30,
          pricePaise: 40000,
          status: 'AVAILABLE',
        ),
        VenueSlotModel(
          id: 's2',
          courtId: court.id,
          venueId: 'venue_1',
          date: '2026-11-21',
          startTime: '07:30 PM',
          endTime: '08:00 PM',
          startTimestampMs: nowMs + 5400000,
          endTimestampMs: nowMs + 7200000,
          durationMinutes: 30,
          pricePaise: 40000,
          status: 'BOOKED', // This 30m block is booked!
        ),
      ];

      // A 1-hour booking from 07:00 PM to 08:00 PM overlaps with s2 (which is booked)
      final status = VenueRepository.evaluateIntervalStatus(
        granularSlots: granularSlots,
        startTime: '07:00 PM',
        durationMinutes: 60,
        closeMinutes: 1380, // 11:00 PM
      );

      expect(status, 'BOOKED');
    });

    test('4. evaluateIntervalStatus correctly flags PAST slots as non-bookable', () {
      final granularSlots = [
        const VenueSlotModel(
          id: 's_past',
          courtId: 'court_1',
          venueId: 'venue_1',
          date: '2026-11-21',
          startTime: '09:00 AM',
          endTime: '09:30 AM',
          startTimestampMs: 1000,
          endTimestampMs: 2000,
          durationMinutes: 30,
          pricePaise: 40000,
          status: 'PAST',
        ),
      ];

      final status = VenueRepository.evaluateIntervalStatus(
        granularSlots: granularSlots,
        startTime: '09:00 AM',
        durationMinutes: 30,
        closeMinutes: 1380,
      );

      expect(status, 'PAST');
    });

    test('5. Intervals extending beyond closing time return EXCEEDS_CLOSING', () {
      final granularSlots = [
        const VenueSlotModel(
          id: 's_late',
          courtId: 'court_1',
          venueId: 'venue_1',
          date: '2026-11-21',
          startTime: '10:30 PM',
          endTime: '11:00 PM',
          startTimestampMs: 100000,
          endTimestampMs: 200000,
          durationMinutes: 30,
          pricePaise: 40000,
          status: 'AVAILABLE',
        ),
      ];

      // Venue closes at 11:00 PM (1380m). A 60-min booking starting at 10:30 PM (1350m) ends at 11:30 PM (1410m)
      final status = VenueRepository.evaluateIntervalStatus(
        granularSlots: granularSlots,
        startTime: '10:30 PM',
        durationMinutes: 60,
        closeMinutes: 1380,
      );

      expect(status, 'EXCEEDS_CLOSING');
    });

    test('6. Composite slot creation preserves accurate interval and price in paise', () {
      final composite = VenueRepository.createCompositeSlot(
        court: court,
        venueId: 'venue_1',
        dateStr: '2026-12-25',
        startTime: '07:00 PM',
        durationMinutes: 60,
      );

      expect(composite.startTime, '07:00 PM');
      expect(composite.endTime, '08:00 PM');
      expect(composite.durationMinutes, 60);
      expect(composite.pricePaise, 80000);
      expect(composite.isAvailable, true);
    });

    test('7. Active hold blocks interval but expired hold releases it', () {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final activeHoldSlots = [
        VenueSlotModel(
          id: 's_held',
          courtId: court.id,
          venueId: 'venue_1',
          date: '2026-12-25',
          startTime: '08:00 PM',
          endTime: '08:30 PM',
          startTimestampMs: nowMs + 10000,
          endTimestampMs: nowMs + 30000,
          durationMinutes: 30,
          pricePaise: 40000,
          status: 'HELD',
          heldByUserId: 'user_other',
          holdExpiresAtMs: nowMs + 600000, // 10 min future
        ),
      ];

      final heldStatus = VenueRepository.evaluateIntervalStatus(
        granularSlots: activeHoldSlots,
        startTime: '08:00 PM',
        durationMinutes: 30,
        closeMinutes: 1380,
      );
      expect(heldStatus, 'HELD');

      final expiredHoldSlots = [
        VenueSlotModel(
          id: 's_held',
          courtId: court.id,
          venueId: 'venue_1',
          date: '2026-12-25',
          startTime: '08:00 PM',
          endTime: '08:30 PM',
          startTimestampMs: nowMs + 10000,
          endTimestampMs: nowMs + 30000,
          durationMinutes: 30,
          pricePaise: 40000,
          status: 'HELD',
          heldByUserId: 'user_other',
          holdExpiresAtMs: nowMs - 5000, // expired 5 seconds ago
        ),
      ];

      final releasedStatus = VenueRepository.evaluateIntervalStatus(
        granularSlots: expiredHoldSlots,
        startTime: '08:00 PM',
        durationMinutes: 30,
        closeMinutes: 1380,
      );
      expect(releasedStatus, 'AVAILABLE');
    });

    test('8. Bug 2 Verification: Today at 6 AM, 12 PM, 7 PM, 10 PM & Midnight IST', () {
      final targetDate = DateTime.now().toUtc().add(const Duration(days: 7));
      final dateStr =
          '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';
      const opHours = '06:00 AM - 11:00 PM';

      DateTime utcForIstTime(int hour, int minute) => DateTime.utc(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            hour,
            minute,
          ).subtract(const Duration(minutes: 330));

      // At 6:00 AM IST: 06:00 AM is already started -> PAST, 06:30 AM -> AVAILABLE
      final slots6am = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: dateStr,
        operatingHours: opHours,
        activeBookings: const [],
        nowUtcOverride: utcForIstTime(6, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(slots6am.firstWhere((s) => s.startTime == '06:00 AM').status, 'PAST');
      expect(slots6am.firstWhere((s) => s.startTime == '06:30 AM').status, 'AVAILABLE');

      // At 12:00 PM IST: morning & 12:00 PM -> PAST, 12:30 PM -> AVAILABLE
      final slots12pm = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: dateStr,
        operatingHours: opHours,
        activeBookings: const [],
        nowUtcOverride: utcForIstTime(12, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(slots12pm.firstWhere((s) => s.startTime == '11:30 AM').status, 'PAST');
      expect(slots12pm.firstWhere((s) => s.startTime == '12:00 PM').status, 'PAST');
      expect(slots12pm.firstWhere((s) => s.startTime == '12:30 PM').status, 'AVAILABLE');

      // At 7:00 PM IST: ALL morning & afternoon slots + 07:00 PM -> PAST, 07:30 PM -> AVAILABLE
      final slots7pm = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: dateStr,
        operatingHours: opHours,
        activeBookings: const [],
        nowUtcOverride: utcForIstTime(19, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(slots7pm.firstWhere((s) => s.startTime == '06:00 AM').status, 'PAST');
      expect(slots7pm.firstWhere((s) => s.startTime == '06:30 PM').status, 'PAST');
      expect(slots7pm.firstWhere((s) => s.startTime == '07:00 PM').status, 'PAST');
      expect(slots7pm.firstWhere((s) => s.startTime == '07:30 PM').status, 'AVAILABLE');

      // At 7:15 PM IST (in-progress slot check): 07:00 PM - 07:30 PM is currently running -> PAST
      final slots715pm = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: dateStr,
        operatingHours: opHours,
        activeBookings: const [],
        nowUtcOverride: utcForIstTime(19, 15),
        serverClockSkewOverrideMs: 0,
      );
      expect(slots715pm.firstWhere((s) => s.startTime == '07:00 PM').isAvailable, false);
      expect(slots715pm.firstWhere((s) => s.startTime == '07:30 PM').isAvailable, true);

      // At 10:00 PM IST: 10:00 PM -> PAST, only 10:30 PM -> AVAILABLE (for 30m)
      final slots10pm = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: dateStr,
        operatingHours: opHours,
        activeBookings: const [],
        nowUtcOverride: utcForIstTime(22, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(slots10pm.firstWhere((s) => s.startTime == '10:00 PM').status, 'PAST');
      expect(slots10pm.firstWhere((s) => s.startTime == '10:30 PM').status, 'AVAILABLE');

      // At Midnight (12:00 AM) IST: All slots on Dec 15 are AVAILABLE; Dec 14 is entirely PAST
      final slotsMidnight = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: dateStr,
        operatingHours: opHours,
        activeBookings: const [],
        nowUtcOverride: utcForIstTime(0, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(slotsMidnight.every((s) => s.status == 'AVAILABLE'), true);

      final prevDate = targetDate.subtract(const Duration(days: 1));
      final prevDateStr =
          '${prevDate.year.toString().padLeft(4, '0')}-${prevDate.month.toString().padLeft(2, '0')}-${prevDate.day.toString().padLeft(2, '0')}';
      final yesterdaySlotsAtMidnight = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: prevDateStr,
        operatingHours: opHours,
        activeBookings: const [],
        nowUtcOverride: utcForIstTime(0, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(yesterdaySlotsAtMidnight.every((s) => s.status == 'PAST'), true);
    });

    test('9. Bug 1 Verification: Confirmed BOOKED slots merge cleanly and never disappear', () {
      final confirmedBooking = {
        'bookingId': 'bk_confirmed_1',
        'venueId': 'venue_1',
        'courtId': court.id,
        'bookingDate': '2026-12-20',
        'startTime': '07:00 PM',
        'endTime': '08:00 PM',
        'durationMinutes': 60,
        'bookingStatus': 'CONFIRMED',
      };
      final activeHold = {
        'bookingId': 'bk_hold_1',
        'venueId': 'venue_1',
        'courtId': court.id,
        'bookingDate': '2026-12-20',
        'startTime': '08:30 PM',
        'endTime': '09:00 PM',
        'durationMinutes': 30,
        'bookingStatus': 'HELD',
        'holdExpiresAt': DateTime.utc(2026, 12, 20, 12, 0).millisecondsSinceEpoch + 600000,
        'userId': 'u_other',
      };

      // Primary empty (e.g. initial snapshot hasn't synced backend record yet) still keeps backend records!
      final merged = VenueRepository.mergeBookingRecords(
        primaryBookings: const [],
        secondaryBookings: [confirmedBooking, activeHold],
      );
      final slots = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: '2026-12-20',
        operatingHours: '06:00 AM - 11:00 PM',
        activeBookings: merged,
        nowUtcOverride: DateTime.utc(2026, 12, 20, 12, 0),
        serverClockSkewOverrideMs: 0,
      );

      expect(slots.firstWhere((s) => s.startTime == '07:00 PM').status, 'BOOKED');
      expect(slots.firstWhere((s) => s.startTime == '07:30 PM').status, 'BOOKED');
      expect(slots.firstWhere((s) => s.startTime == '08:30 PM').status, 'HELD');

      // Primary Firestore cancellation overrides secondary stale hold/booking for same bookingId
      final cancelledUpdate = {
        ...confirmedBooking,
        'bookingStatus': 'CANCELLED',
      };
      final mergedAfterCancel = VenueRepository.mergeBookingRecords(
        primaryBookings: [cancelledUpdate],
        secondaryBookings: [confirmedBooking],
      );
      final slotsAfterCancel = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: '2026-12-20',
        operatingHours: '06:00 AM - 11:00 PM',
        activeBookings: mergedAfterCancel,
        nowUtcOverride: DateTime.utc(2026, 12, 20, 12, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(slotsAfterCancel.firstWhere((s) => s.startTime == '07:00 PM').status, 'AVAILABLE');
    });

    test('10. Holidays, Blocked Intervals & Midnight 12:00 AM closing work accurately', () {
      // Holiday closes entire date
      final holidaySlots = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: '2026-12-26',
        operatingHours: '06:00 AM - 11:00 PM',
        activeBookings: const [],
        closedDates: const ['2026-12-26'],
        nowUtcOverride: DateTime.utc(2026, 12, 20, 12, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(holidaySlots.every((s) => s.status == 'BLOCKED' && !s.isAvailable), true);
      expect(
        VenueRepository.evaluateIntervalStatus(
          granularSlots: holidaySlots,
          startTime: '08:00 AM',
          durationMinutes: 60,
          closeMinutes: 1380,
        ),
        'BLOCKED',
      );

      // Court-specific blocked maintenance interval + midnight closing
      final midnightOp = BookingTimeUtils.parseOperatingHours('06:00 AM - 12:00 AM');
      expect(midnightOp.closeMinutes, 1440);
      final blockedAndMidnightSlots = repo.generateGranularSlots(
        venueId: 'venue_1',
        court: court,
        dateStr: '2026-12-27',
        operatingHours: '06:00 AM - 12:00 AM',
        activeBookings: const [],
        blockedIntervals: const [
          {'courtId': 'court_test_1', 'date': '2026-12-27', 'startTime': '02:00 PM', 'endTime': '04:00 PM'},
        ],
        nowUtcOverride: DateTime.utc(2026, 12, 20, 12, 0),
        serverClockSkewOverrideMs: 0,
      );
      expect(blockedAndMidnightSlots.firstWhere((s) => s.startTime == '02:00 PM').status, 'BLOCKED');
      expect(blockedAndMidnightSlots.firstWhere((s) => s.startTime == '03:30 PM').status, 'BLOCKED');
      expect(blockedAndMidnightSlots.firstWhere((s) => s.startTime == '11:30 PM').status, 'AVAILABLE');
    });

    test('11. Venue timezone isolation across midnight rollover (IST vs US EST)', () {
      // UTC instant: 2026-12-15 19:00 UTC -> 2026-12-16 00:30 AM IST (+5:30), 2026-12-15 02:00 PM EST (-5:00)
      final utcInstant = DateTime.utc(2026, 12, 15, 19, 0);
      final istLocal = BookingTimeUtils.getVenueLocalNow(nowUtc: utcInstant, utcOffsetMinutes: 330);
      final estLocal = BookingTimeUtils.getVenueLocalNow(nowUtc: utcInstant, utcOffsetMinutes: -300);

      expect(BookingTimeUtils.formatDateYmd(istLocal), '2026-12-16');
      expect(istLocal.hour * 60 + istLocal.minute, 30);

      expect(BookingTimeUtils.formatDateYmd(estLocal), '2026-12-15');
      expect(estLocal.hour * 60 + estLocal.minute, 14 * 60);
    });
  });
}
