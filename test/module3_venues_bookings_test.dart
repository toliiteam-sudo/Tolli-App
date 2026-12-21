import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/models/booking_model.dart';
import 'package:tolii/models/venue_model.dart';
import 'package:tolii/modules/bookings/controllers/bookings_controller.dart';
import 'package:tolii/modules/bookings/services/bookings_api_service.dart';
import 'package:tolii/modules/catalog/controllers/catalog_controller.dart';
import 'package:tolii/modules/catalog/services/catalog_api_service.dart';
import 'package:tolii/modules/venues/controllers/venues_controller.dart';
import 'package:tolii/modules/venues/services/venues_api_service.dart';
import 'package:tolii/repositories/booking_repository.dart';
import 'package:tolii/repositories/venue_repository.dart';
import 'package:tolii/views/booking_review_screen.dart';
import 'package:tolii/views/my_bookings_screen.dart';
import 'package:tolii/views/venues_landing_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BookingsController.instance.clear();
  });

  group('Module 3: Venues, Availability, Coupons & Bookings REST Tests', () {
    test('1. VenuesApiService & VenuesController query /api/venues & /api/venues/:id cleanly', () async {
      Uri? lastVenuesUri;
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/venues') {
          lastVenuesUri = request.url;
          return http.Response(
            jsonEncode({
              'success': true,
              'venues': [
                {
                  'id': 'venue_sidsar_arena',
                  'name': 'Sports Arena Sidsar',
                  'address': 'Sidsar Road, Bhavnagar',
                  'city': 'Bhavnagar',
                  'latitude': 21.7235,
                  'longitude': 72.1319,
                  'distanceKm': 2.4,
                  'rating': 4.8,
                  'reviewsCount': 142,
                  'supportedSports': ['Box Cricket', 'Pickleball'],
                  'imageUrls': ['venue_sidsar_1', 'https://api.tolii.in/uploads/v2.jpg'],
                  'facilities': ['Floodlights'],
                  'operatingHours': '06:00 AM - 11:00 PM',
                  'openMinute': 360,
                  'closeMinute': 1380,
                  'rules': ['Report 10 mins early'],
                  'cancellationPolicy': '100% 24h+, 50% 12-24h',
                  'startingPricePaise': 60000,
                  'isPopular': true,
                  'courts': [
                    {
                      'id': 'court_sidsar_cricket_1',
                      'venueId': 'venue_sidsar_arena',
                      'name': 'Box Cricket Arena 1',
                      'sportName': 'Box Cricket',
                      'capacity': 14,
                      'surfaceType': 'Synthetic Turf',
                      'hourlyRatePaise': 80000,
                      'minBookingMinutes': 30,
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/venues/venue_sidsar_arena') {
          return http.Response(
            jsonEncode({
              'success': true,
              'venue': {
                'id': 'venue_sidsar_arena',
                'name': 'Sports Arena Sidsar',
                'address': 'Sidsar Road, Bhavnagar',
                'city': 'Bhavnagar',
                'rating': 4.9,
                'reviewsCount': 150,
                'supportedSports': ['Box Cricket'],
                'imageUrls': ['venue_sidsar_1'],
                'courts': [],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: MemoryTokenStorage(),
        baseUrl: 'https://api.tolii.in',
      );
      final venuesCtrl = VenuesController.instance;
      venuesCtrl.configureForTest(apiService: VenuesApiService(client: client));

      await venuesCtrl.loadVenues(
        city: 'Bhavnagar',
        lat: 21.76,
        lng: 72.15,
        sport: 'Box Cricket',
        filter: 'nearby',
        search: 'Sidsar',
      );

      expect(lastVenuesUri?.queryParameters['city'], 'Bhavnagar');
      expect(lastVenuesUri?.queryParameters['sport'], 'Box Cricket');
      expect(lastVenuesUri?.queryParameters['filter'], 'nearby');
      expect(lastVenuesUri?.queryParameters['sort'], 'nearby');
      expect(lastVenuesUri?.queryParameters['search'], 'Sidsar');
      expect(lastVenuesUri?.queryParameters['lat'], '21.76');
      expect(lastVenuesUri?.queryParameters['lng'], '72.15');

      expect(venuesCtrl.venues.length, 1);
      final venue = venuesCtrl.venues.first;
      expect(venue.distanceKm, 2.4);
      expect(venue.courts.first.sportId, 'Box Cricket');
      expect(venue.imageAssets.first, 'assets/images/pickleball_courts.png');
      expect(venue.imageAssets[1], 'https://api.tolii.in/uploads/v2.jpg');

      final detail = await venuesCtrl.fetchVenueDetail('venue_sidsar_arena');
      expect(detail?.rating, 4.9);
      expect(detail?.reviewsCount, 150);
    });

    test('2. BookingsApiService parses 30-min availability & coupons and computes composite server slot price', () async {
      final storage = MemoryTokenStorage(
        accessToken: 'jwt_access',
        refreshToken: 'jwt_refresh',
        userId: 'u_1',
      );

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/bookings/availability') {
          expect(request.url.queryParameters['venueId'], 'venue_sidsar_arena');
          expect(request.url.queryParameters['courtId'], 'court_1');
          expect(request.url.queryParameters['date'], '2026-12-26');
          return http.Response(
            jsonEncode({
              'success': true,
              'venueId': 'venue_sidsar_arena',
              'courtId': 'court_1',
              'date': '2026-12-26',
              'isHoliday': false,
              'hourlyRatePaise': 80000,
              'minBookingMinutes': 30,
              'openMinute': 360,
              'closeMinute': 1380,
              'slots': [
                {
                  'slotId': 'court_1_2026-12-26_1080_1110',
                  'startMinute': 1080,
                  'endMinute': 1110,
                  'startTime': '06:00 PM',
                  'endTime': '06:30 PM',
                  'startTimestampMs': 1798288200000,
                  'endTimestampMs': 1798290000000,
                  'pricePaise': 50000, // Peak evening pricingPeriod
                  'status': 'AVAILABLE',
                  'isAvailable': true,
                },
                {
                  'slotId': 'court_1_2026-12-26_1110_1140',
                  'startMinute': 1110,
                  'endMinute': 1140,
                  'startTime': '06:30 PM',
                  'endTime': '07:00 PM',
                  'startTimestampMs': 1798290000000,
                  'endTimestampMs': 1798291800000,
                  'pricePaise': 50000,
                  'status': 'AVAILABLE',
                  'isAvailable': true,
                },
                {
                  'slotId': 'court_1_2026-12-26_1140_1170',
                  'startMinute': 1140,
                  'endMinute': 1170,
                  'startTime': '07:00 PM',
                  'endTime': '07:30 PM',
                  'startTimestampMs': 1798291800000,
                  'endTimestampMs': 1798293600000,
                  'pricePaise': 50000,
                  'status': 'BOOKED',
                  'isAvailable': false,
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/coupons') {
          expect(request.headers['Authorization'], 'Bearer jwt_access');
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'success': true,
                'coupons': [
                  {
                    'code': 'TOLII150',
                    'title': 'Flat ₹150 Off',
                    'description': 'Min booking ₹500',
                    'discountType': 'FIXED_PAISE',
                    'discountValue': 15000,
                    'minBookingPaise': 50000,
                    'maxDiscountPaise': 15000,
                    'isEligible': true,
                    'discountPaise': 15000,
                    'discountRupees': 150,
                    'finalPayablePaise': 85000,
                  },
                ],
              }),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/api/coupons/validate') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['code'], 'TOLII150');
          expect(body['amountPaise'], 100000);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'success': true,
                'isEligible': true,
                'code': 'TOLII150',
                'title': 'Flat ₹150 Off',
                'discountPaise': 15000,
                'discountRupees': 150.0,
                'courtPricePaise': 100000,
                'finalPayablePaise': 85000,
              }),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      final api = BookingsApiService(client: client);

      final avail = await api.getCourtAvailability(
        venueId: 'venue_sidsar_arena',
        courtId: 'court_1',
        date: '2026-12-26',
      );
      expect(avail.slots.length, 3);
      expect(avail.slots.last.status, 'BOOKED');
      expect(avail.slots.last.isAvailable, false);

      const court = CourtModel(
        id: 'court_1',
        name: 'Box Cricket Arena 1',
        sportId: 'Box Cricket',
        capacity: 14,
        surfaceType: 'Turf',
        hourlyRatePaise: 80000,
      );
      final composite = VenueRepository.createCompositeSlot(
        court: court,
        venueId: 'venue_sidsar_arena',
        dateStr: '2026-12-26',
        startTime: '06:00 PM',
        durationMinutes: 60,
        serverSlots: avail.slots,
      );
      expect(composite.pricePaise, 100000); // Summed peak server slots (50k + 50k), NOT 80k!

      final coupons = await api.getCoupons(
        venueId: 'venue_sidsar_arena',
        sportId: 'Box Cricket',
        amountPaise: 100000,
      );
      expect(coupons.success, true);
      expect(coupons.coupons.first.finalPayablePaise, 85000);

      final valRes = await api.validateCoupon(
        code: 'tolii150',
        venueId: 'venue_sidsar_arena',
        sportId: 'Box Cricket',
        amountPaise: 100000,
      );
      expect(valRes.isEligible, true);
      expect(valRes.discountPaise, 15000);
      expect(valRes.finalPayablePaise, 85000);
    });

    test('3. BookingsApiService & BookingRepository complete prepare -> verify / conflict -> release-hold -> my bookings -> cancel -> link-game', () async {
      final storage = MemoryTokenStorage(
        accessToken: 'jwt_access',
        refreshToken: 'jwt_refresh',
        userId: 'u_99',
      );
      bool releasedHold = false;
      String? linkedGameId;

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/bookings/prepare-payment') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['venueId'], 'venue_sidsar_arena');
          expect(body['courtId'], 'court_1');
          expect(body['date'], '2026-12-26');
          expect(body['startTime'], '06:00 PM');
          expect(body['durationMinutes'], 60);
          expect(body['couponCode'], 'TOLII150');
          return http.Response(
            jsonEncode({
              'success': true,
              'bookingId': 'bk_test_1',
              'razorpayOrderId': 'order_rzp_1',
              'amountPaise': 65000,
              'originalAmountPaise': 80000,
              'discountPaise': 15000,
              'currency': 'INR',
              'keyId': 'rzp_test_U2pbnXsfiPJR0w',
              'holdExpiresAtMs': 1798300000000,
              'booking': {
                'id': 'bk_test_1',
                'userId': 'u_99',
                'venueId': 'venue_sidsar_arena',
                'courtId': 'court_1',
                'slotId': 'court_1_2026-12-26_1080_1140',
                'sportId': 'Box Cricket',
                'sportName': 'Box Cricket',
                'venueName': 'Sports Arena Sidsar',
                'venueAddress': 'Bhavnagar',
                'venueImageUrl': 'venue_sidsar_1',
                'courtName': 'Arena 1',
                'bookingDate': '2026-12-26',
                'startTime': '06:00 PM',
                'endTime': '07:00 PM',
                'startTimestampMs': 1798288200000,
                'endTimestampMs': 1798291800000,
                'durationMinutes': 60,
                'amountPaise': 80000,
                'discountPaise': 15000,
                'feePaise': 0,
                'finalAmountPaise': 65000,
                'bookingStatus': 'HELD',
                'paymentStatus': 'CREATED',
                'appliedCouponCode': 'TOLII150',
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/payments/verify') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['razorpayPaymentId'] == 'pay_conflict') {
            return http.Response(
              jsonEncode({
                'success': false,
                'code': 'BOOKING_CONFLICT_REFUND_PENDING',
                'message': 'Hold expired, refund initiated.',
              }),
              409,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'booking': {
                'id': 'bk_test_1',
                'userId': 'u_99',
                'venueId': 'venue_sidsar_arena',
                'courtId': 'court_1',
                'bookingDate': '2026-12-26',
                'startTime': '06:00 PM',
                'endTime': '07:00 PM',
                'durationMinutes': 60,
                'amountPaise': 80000,
                'discountPaise': 15000,
                'finalAmountPaise': 65000,
                'bookingStatus': 'CONFIRMED',
                'paymentStatus': 'CAPTURED',
                'razorpayOrderId': 'order_rzp_1',
                'razorpayPaymentId': body['razorpayPaymentId'],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/bookings/bk_test_1/release-hold') {
          releasedHold = true;
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (request.url.path == '/api/bookings/me') {
          return http.Response(
            jsonEncode({
              'success': true,
              'bookings': [
                {
                  'id': 'bk_test_1',
                  'userId': 'u_99',
                  'venueName': 'Sports Arena Sidsar',
                  'courtName': 'Arena 1',
                  'sportName': 'Box Cricket',
                  'bookingDate': '2026-12-26',
                  'startTime': '06:00 PM',
                  'endTime': '07:00 PM',
                  'startTimestampMs': 1798288200000,
                  'endTimestampMs': 1798291800000,
                  'durationMinutes': 60,
                  'finalAmountPaise': 65000,
                  'bookingStatus': 'CONFIRMED',
                  'paymentStatus': 'CAPTURED',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/bookings/bk_test_1' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'booking': {
                'id': 'bk_test_1',
                'userId': 'u_99',
                'venueName': 'Sports Arena Sidsar',
                'bookingStatus': 'CONFIRMED',
                'finalAmountPaise': 65000,
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/bookings/bk_test_1/cancel') {
          return http.Response(
            jsonEncode({
              'success': true,
              'refundTier': 'FULL_REFUND',
              'refundPercentage': 100,
              'refundAmountPaise': 65000,
              'booking': {
                'id': 'bk_test_1',
                'userId': 'u_99',
                'venueName': 'Sports Arena Sidsar',
                'bookingStatus': 'CANCELLED',
                'refundAmountPaise': 65000,
                'refundStatus': 'REFUNDED',
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/bookings/bk_test_1/link-game') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          linkedGameId = body['gameId']?.toString();
          return http.Response(jsonEncode({'success': true}), 200);
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      final api = BookingsApiService(client: client);
      final bookingCtrl = BookingsController.instance;
      bookingCtrl.configureForTest(apiService: api);
      final bookingRepo = BookingRepository();
      bookingRepo.configureForTest(apiService: api);

      final prep = await api.preparePayment(
        venueId: 'venue_sidsar_arena',
        courtId: 'court_1',
        date: '2026-12-26',
        startTime: '06:00 PM',
        durationMinutes: 60,
        couponCode: 'TOLII150',
        sportId: 'Box Cricket',
      );
      expect(prep.success, true);
      expect(prep.amountPaise, 65000);
      expect(prep.courtPricePaise, 80000);
      expect(prep.discountPaise, 15000);
      expect(prep.keyId, 'rzp_test_U2pbnXsfiPJR0w');

      final conflictVerify = await api.verifyPayment(
        bookingId: 'bk_test_1',
        razorpayOrderId: 'order_rzp_1',
        razorpayPaymentId: 'pay_conflict',
        razorpaySignature: 'sig',
      );
      expect(conflictVerify.success, false);
      expect(conflictVerify.isConflictRefundPending, true);

      final okVerify = await api.verifyPayment(
        bookingId: 'bk_test_1',
        razorpayOrderId: 'order_rzp_1',
        razorpayPaymentId: 'pay_ok_1',
        razorpaySignature: 'sig_ok',
      );
      expect(okVerify.success, true);
      expect(okVerify.booking?.bookingStatus, BookingStatus.confirmed);

      expect(await api.releaseHold('bk_test_1'), true);
      expect(releasedHold, true);

      await bookingCtrl.loadMyBookings();
      expect(bookingCtrl.bookings.length, 1);

      await bookingRepo.linkGameToBooking('bk_test_1', 'act_123');
      expect(linkedGameId, 'act_123');

      final cancelRes = await bookingCtrl.cancelBooking('bk_test_1');
      expect(cancelRes.success, true);
      expect(cancelRes.refundAmountPaise, 65000);
      expect(bookingCtrl.bookings.first.bookingStatus, BookingStatus.cancelled);
      expect(bookingCtrl.bookings.first.refundStatus, 'REFUNDED');
    });

    testWidgets('4. VenuesLandingScreen renders live REST venues + CatalogController sports', (tester) async {
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/catalog/sports') {
          return http.Response(
            jsonEncode({
              'success': true,
              'venueSports': [
                {'id': 's1', 'slug': 'boxCricket', 'name': 'Box Cricket', 'isVenueSport': true},
                {'id': 's2', 'slug': 'pickleball', 'name': 'Pickleball', 'isVenueSport': true},
              ],
              'sports': [
                {'id': 's1', 'slug': 'boxCricket', 'name': 'Box Cricket', 'isVenueSport': true},
                {'id': 's2', 'slug': 'pickleball', 'name': 'Pickleball', 'isVenueSport': true},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/catalog/banners') {
          return http.Response(jsonEncode({'success': true, 'banners': []}), 200);
        }
        if (request.url.path == '/api/config') {
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (request.url.path == '/api/venues') {
          return http.Response(
            jsonEncode({
              'success': true,
              'venues': [
                {
                  'id': 'v_live_1',
                  'name': 'Live MySQL Turf',
                  'address': 'Waghawadi Rd, Bhavnagar',
                  'city': 'Bhavnagar',
                  'distanceKm': 1.2,
                  'rating': 4.9,
                  'reviewsCount': 85,
                  'supportedSports': ['Box Cricket', 'Pickleball'],
                  'imageUrls': ['venue_sidsar_1'],
                  'startingPricePaise': 70000,
                  'courts': [],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: MemoryTokenStorage(),
        baseUrl: 'https://api.tolii.in',
      );
      CatalogController.instance.configureForTest(apiService: CatalogApiService(client: client));
      VenuesController.instance.configureForTest(apiService: VenuesApiService(client: client));

      await tester.pumpWidget(const MaterialApp(home: VenuesLandingScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Live MySQL Turf'), findsOneWidget);
      expect(find.text('1.2 km'), findsOneWidget);
      expect(find.text('₹700 / hr'), findsOneWidget);
    });

    testWidgets('5. BookingReviewScreen shows 3-tier refund policy & server-calculated breakdown', (tester) async {
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/catalog/sports') {
          return http.Response(jsonEncode({'success': true, 'sports': []}), 200);
        }
        if (request.url.path == '/api/catalog/banners') {
          return http.Response(jsonEncode({'success': true, 'banners': []}), 200);
        }
        if (request.url.path == '/api/config') {
          return http.Response(
            jsonEncode({
              'success': true,
              'config': {'razorpayMode': 'test'},
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });
      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: MemoryTokenStorage(),
        baseUrl: 'https://api.tolii.in',
      );
      CatalogController.instance.configureForTest(apiService: CatalogApiService(client: client));

      const venue = VenueModel(
        id: 'venue_sidsar_arena',
        name: 'Sports Arena Sidsar',
        address: 'Sidsar Road, Bhavnagar',
        city: 'Bhavnagar',
        latitude: 21.72,
        longitude: 72.13,
        rating: 4.8,
        reviewsCount: 142,
        supportedSports: ['Box Cricket'],
        imageAssets: ['assets/images/pickleball_courts.png'],
        facilities: ['Floodlights'],
        operatingHours: '06:00 AM - 11:00 PM',
        rules: [],
        cancellationPolicy: '100% refund 24h+, 50% 12-24h',
        startingPricePaise: 80000,
        courts: [],
      );
      const court = CourtModel(
        id: 'court_1',
        name: 'Arena 1',
        sportId: 'Box Cricket',
        capacity: 14,
        surfaceType: 'Turf',
        hourlyRatePaise: 80000,
      );
      const slot = VenueSlotModel(
        id: 'slot_1',
        courtId: 'court_1',
        venueId: 'venue_sidsar_arena',
        date: '2026-12-26',
        startTime: '06:00 PM',
        endTime: '07:00 PM',
        startTimestampMs: 1798288200000,
        endTimestampMs: 1798291800000,
        durationMinutes: 60,
        pricePaise: 80000,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: BookingReviewScreen(venue: venue, court: court, slot: slot),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('24+ hours before start: 100% refund'), findsOneWidget);
      expect(find.textContaining('12–24 hours before start: 50% refund'), findsOneWidget);
      expect(find.text('Pay ₹800 via Razorpay'), findsOneWidget);
    });

    testWidgets('6. MyBookingsScreen displays bookings across tabs from BookingsController', (tester) async {
      final storage = MemoryTokenStorage(
        accessToken: 'jwt_access',
        refreshToken: 'jwt_refresh',
        userId: 'u_99',
      );
      final futureMs = DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch;
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/bookings/me') {
          return http.Response(
            jsonEncode({
              'success': true,
              'bookings': [
                {
                  'id': 'bk_up_1',
                  'userId': 'u_99',
                  'venueName': 'Upcoming Sidsar Court',
                  'courtName': 'Court A',
                  'sportName': 'Pickleball',
                  'bookingDate': '2026-12-26',
                  'startTime': '07:00 PM',
                  'endTime': '08:00 PM',
                  'startTimestampMs': futureMs,
                  'endTimestampMs': futureMs + 3600000,
                  'durationMinutes': 60,
                  'finalAmountPaise': 60000,
                  'bookingStatus': 'CONFIRMED',
                  'paymentStatus': 'CAPTURED',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });
      final client = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrl: 'https://api.tolii.in',
      );
      BookingsController.instance.configureForTest(
        apiService: BookingsApiService(client: client),
      );

      await tester.pumpWidget(const MaterialApp(home: MyBookingsScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Upcoming Sidsar Court'), findsOneWidget);
      expect(find.text('₹600'), findsOneWidget);
      expect(find.text('CONFIRMED'), findsOneWidget);
    });
  });
}
