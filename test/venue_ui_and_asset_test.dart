import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tolii/constants/app_assets.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/modules/bookings/services/bookings_api_service.dart';
import 'package:tolii/modules/catalog/controllers/catalog_controller.dart';
import 'package:tolii/modules/catalog/services/catalog_api_service.dart';
import 'package:tolii/modules/venues/controllers/venues_controller.dart';
import 'package:tolii/modules/venues/services/venues_api_service.dart';
import 'package:tolii/repositories/venue_repository.dart';
import 'package:tolii/views/venues_landing_screen.dart';
import 'package:tolii/views/select_court_date_slot_screen.dart';
import 'package:tolii/widgets/custom_bottom_nav_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ApiClient buildVenueMockClient() {
    final venuesJson = [
      {
        'id': 'venue_sidsar',
        'name': 'Sports Arena Sidsar',
        'address': 'Sidsar Road, Bhavnagar',
        'city': 'Bhavnagar',
        'latitude': 21.72,
        'longitude': 72.13,
        'distanceKm': 1.8,
        'rating': 4.8,
        'reviewsCount': 120,
        'supportedSports': ['Box Cricket', 'Badminton'],
        'imageUrls': [AppAssets.pickleballCourtsPng],
        'facilities': ['Floodlights'],
        'operatingHours': '06:00 AM - 11:00 PM',
        'openMinute': 360,
        'closeMinute': 1380,
        'rules': ['Wear non-marking shoes'],
        'cancellationPolicy': '100% refund 24h prior',
        'startingPricePaise': 60000,
        'isPopular': true,
        'courts': [
          {
            'id': 'court_badminton_1',
            'venueId': 'venue_sidsar',
            'name': 'Court 1',
            'sportId': 'Badminton',
            'capacity': 4,
            'surfaceType': 'Wooden',
            'hourlyRatePaise': 60000,
            'isActive': true,
            'minBookingMinutes': 30,
          },
        ],
      },
      {
        'id': 'venue_football',
        'name': 'Victory Football Turf',
        'address': 'Kalanala, Bhavnagar',
        'city': 'Bhavnagar',
        'latitude': 21.76,
        'longitude': 72.15,
        'distanceKm': 2.4,
        'rating': 4.6,
        'reviewsCount': 85,
        'supportedSports': ['Football', 'Box Cricket'],
        'imageUrls': [AppAssets.ahmedabadPng],
        'facilities': ['Parking'],
        'operatingHours': '06:00 AM - 11:00 PM',
        'openMinute': 360,
        'closeMinute': 1380,
        'rules': ['Turf shoes only'],
        'cancellationPolicy': '100% refund 24h prior',
        'startingPricePaise': 80000,
        'isPopular': false,
        'courts': [
          {
            'id': 'court_fb_1',
            'venueId': 'venue_football',
            'name': 'Turf A',
            'sportId': 'Football',
            'capacity': 14,
            'surfaceType': 'Turf',
            'hourlyRatePaise': 80000,
            'isActive': true,
            'minBookingMinutes': 30,
          },
        ],
      },
    ];

    return ApiClient(
      tokenStorage: MemoryTokenStorage(),
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/venues') {
          final sport = (request.url.queryParameters['sport'] ?? '').toLowerCase();
          final search = (request.url.queryParameters['search'] ?? '').toLowerCase();
          final filtered = venuesJson.where((v) {
            final sports = (v['supportedSports'] as List).map((e) => e.toString().toLowerCase());
            final matchSport = sport.isEmpty || sport == 'all' || sports.contains(sport);
            final matchSearch = search.isEmpty ||
                v['name'].toString().toLowerCase().contains(search) ||
                v['address'].toString().toLowerCase().contains(search);
            return matchSport && matchSearch;
          }).toList();
          return http.Response(jsonEncode({'success': true, 'venues': filtered}), 200);
        }
        if (request.url.path == '/api/bookings/availability') {
          final date = request.url.queryParameters['date'] ?? '2026-12-10';
          return http.Response(
            jsonEncode({
              'success': true,
              'isHoliday': false,
              'serverNowMs': DateTime.now().millisecondsSinceEpoch,
              'slots': [
                {
                  'id': 'slot_0800',
                  'courtId': 'court_badminton_1',
                  'venueId': 'venue_sidsar',
                  'date': date,
                  'startTime': '08:00 AM',
                  'endTime': '08:30 AM',
                  'startMinute': 480,
                  'endMinute': 510,
                  'durationMinutes': 30,
                  'pricePaise': 30000,
                  'status': 'AVAILABLE',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/catalog/sports') {
          return http.Response(
            jsonEncode({
              'success': true,
              'venueSports': ['All', 'Badminton', 'Box Cricket', 'Football'],
              'exploreCategories': [],
              'interestOptions': [],
              'sports': [],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  }

  late VenueRepository venueRepo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final client = buildVenueMockClient();
    final venuesApi = VenuesApiService(client: client);
    final bookingsApi = BookingsApiService(client: client);
    venueRepo = VenueRepository()
      ..configureForTest(venuesApi: venuesApi, bookingsApi: bookingsApi);
    VenuesController.instance.configureForTest(apiService: venuesApi);
    CatalogController.instance.configureForTest(
      apiService: CatalogApiService(client: client),
    );
  });

  tearDown(() {
    VenueRepository().configureForTest(
      venuesApi: VenuesApiService(),
      bookingsApi: BookingsApiService(),
    );
    VenuesController.instance.configureForTest(apiService: VenuesApiService());
    CatalogController.instance.configureForTest(apiService: CatalogApiService());
  });

  group('VenueRepository Data & Filtering Unit Tests', () {

    test('Venue repository success with data', () async {
      final venues = await venueRepo.getVenues();
      expect(venues.isNotEmpty, true);
      expect(venues.first.name, isNotEmpty);
    });

    test('Venue repository sport filtering', () async {
      final badmintonVenues = await venueRepo.getVenues(selectedSport: 'Badminton');
      expect(badmintonVenues.isNotEmpty, true);
      for (final v in badmintonVenues) {
        expect(
          v.supportedSports.any((s) => s.toLowerCase() == 'badminton'),
          true,
        );
      }
    });

    test('Venue repository returning an empty result for unknown query', () async {
      final emptyVenues = await venueRepo.getVenues(searchQuery: 'NonExistentVenue12399');
      expect(emptyVenues.isEmpty, true);
    });

    test('Venue repository stream returns data within timeout threshold', () async {
      final stream = venueRepo.streamVenues(
        timeout: const Duration(milliseconds: 500),
      );
      final firstResult = await stream.first;
      expect(firstResult.isNotEmpty, true);
    });

    test('Venue repository search and filter updates do not return stale results', () async {
      final initial = await venueRepo.getVenues(selectedSport: 'All');
      final cricketOnly = await venueRepo.getVenues(selectedSport: 'Box Cricket');
      final footballOnly = await venueRepo.getVenues(selectedSport: 'Football');

      expect(initial.length >= cricketOnly.length, true);
      expect(cricketOnly.every((v) => v.supportedSports.contains('Box Cricket')), true);
      expect(footballOnly.every((v) => v.supportedSports.contains('Football')), true);
    });

    test('Venue repository getSlots returns generated slots on timeout/fallback', () async {
      final sampleVenue = (await venueRepo.getVenues()).first;
      final sampleCourt = sampleVenue.courts.first;
      final slots = await venueRepo.getSlots(
        venueId: sampleVenue.id,
        court: sampleCourt,
        dateStr: '2026-12-10',
        timeout: const Duration(milliseconds: 500),
      );

      expect(slots.isNotEmpty, true);
      expect(slots.any((s) => s.status == 'AVAILABLE'), true);
    });
  });

  group('Asset Loading & Fallback Widget Tests', () {
    testWidgets('Missing asset image renders errorBuilder fallback widget gracefully', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Image.asset(
              'assets/images/non_existent_image_123.png',
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.sports_rounded,
                key: Key('fallback_sport_icon'),
                size: 24,
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.byKey(const Key('fallback_sport_icon')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CustomBottomNavBar uses AppAssets.venuesNavPng and renders without error', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: CustomBottomNavBar(
              currentIndex: 3,
              onTap: (index) {},
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      final venuesFinder = find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == AppAssets.venuesNavPng,
      );
      expect(venuesFinder, findsOneWidget);
      final venuesImg = tester.widget<Image>(venuesFinder);
      expect(venuesImg.width, equals(24));
      expect(venuesImg.height, equals(24));
      expect(tester.takeException(), isNull);
    });
  });

  group('VenuesLandingScreen Widget & UI State Tests', () {
    testWidgets('VenuesLandingScreen loads and displays venue list', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: VenuesLandingScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Discover'), findsOneWidget);
      expect(find.text('Find places, experiences and people.'), findsOneWidget);
      expect(
        find.text('Search sports, cafés, places or activities'),
        findsOneWidget,
      );
      expect(find.text('Sports Arena Sidsar'), findsOneWidget);
    });

    testWidgets('VenuesLandingScreen search filter displays empty state when no venues match', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: VenuesLandingScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await VenuesController.instance.setSearchQuery('NonExistentVenue999');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('No Venues Found'), findsOneWidget);
      final resetBtn = find.text('Reset Filter');
      expect(resetBtn, findsOneWidget);

      await tester.ensureVisible(resetBtn);
      await tester.pump();
      await tester.tap(resetBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('No Venues Found'), findsNothing);
    });

    testWidgets('VenuesLandingScreen sport chip selection updates list without hanging loader', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: VenuesLandingScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final badmintonChip = find.text('Badminton').first;
      expect(badmintonChip, findsOneWidget);
      await tester.tap(badmintonChip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('SelectCourtDateSlotScreen Date Selector & Slot Loading Tests', () {
    testWidgets('SelectCourtDateSlotScreen date selector renders without overflow', (tester) async {
      final venueRepo = VenueRepository();
      final venues = await venueRepo.getVenues();
      final sampleVenue = venues.first;

      await tester.pumpWidget(
        MaterialApp(
          home: SelectCourtDateSlotScreen(venue: sampleVenue),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Select Date & Time'), findsOneWidget);
      expect(find.text('SELECT DATE'), findsOneWidget);
      expect(find.text('AVAILABLE START TIMES'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Selecting a date refreshes slot list without endless spinner', (tester) async {
      final venueRepo = VenueRepository();
      final venues = await venueRepo.getVenues();
      final sampleVenue = venues.first;

      await tester.pumpWidget(
        MaterialApp(
          home: SelectCourtDateSlotScreen(venue: sampleVenue),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Tap on the 2nd date card
      final dayTwoText = find.text('${DateTime.now().add(const Duration(days: 1)).day}');
      if (dayTwoText.evaluate().isNotEmpty) {
        await tester.tap(dayTwoText.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      // Verify slot list loaded and no progress indicator remains
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SelectCourtDateSlotScreen renders duration chips and manual refresh safely', (tester) async {
      final venueRepo = VenueRepository();
      final venues = await venueRepo.getVenues();
      final sampleVenue = venues.first;

      await tester.pumpWidget(
        MaterialApp(
          home: SelectCourtDateSlotScreen(venue: sampleVenue),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('DURATION'), findsOneWidget);
      expect(find.text('30 min'), findsOneWidget);
      expect(find.text('1 hour'), findsOneWidget);

      await tester.tap(find.text('30 min'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    });
  });
}
