import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/modules/cafes/models/cafe_models.dart';
import 'package:tolii/modules/outings/controllers/outings_controller.dart';
import 'package:tolii/modules/outings/models/outing_models.dart';
import 'package:tolii/modules/outings/services/outings_api_service.dart';
import 'package:tolii/modules/outings/widgets/outing_card.dart';

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<void> clearSession() async {}
  @override
  Future<String?> getAccessToken() async => 'tok';
  @override
  Future<String?> getRefreshToken() async => 'ref';
  @override
  Future<String?> getUserId() async => 'u1';
  @override
  Future<bool> hasSession() async => true;
  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String userId,
  }) async {}
}

void main() {
  test('CafeMenuItemModel calculates TOLII discounted price and savings', () {
    final item = CafeMenuItemModel.fromJson({
      'id': 'm-1',
      'cafeId': 'c-1',
      'name': 'Iced Americano',
      'category': 'coffee',
      'pricePaise': 15000,
      'discountedPricePaise': 14000,
      'offerLabel': '₹10 OFF',
    });

    expect(item.hasToliiDiscount, isTrue);
    expect(item.formattedPrice, '₹150');
    expect(item.formattedDiscountedPrice, '₹140');
    expect(item.formattedSavings, '₹10');
    expect(item.category.displayLabel, 'Coffee');
  });

  test('CafeMenuCategory maps all 8 menu categories cleanly', () {
    expect(CafeMenuCategory.fromString('coffee'), CafeMenuCategory.coffee);
    expect(CafeMenuCategory.fromString('tea'), CafeMenuCategory.tea);
    expect(CafeMenuCategory.fromString('cold_drinks'), CafeMenuCategory.coldDrinks);
    expect(CafeMenuCategory.fromString('snacks'), CafeMenuCategory.snacks);
    expect(CafeMenuCategory.fromString('pizza_burgers'), CafeMenuCategory.pizzaBurgers);
    expect(CafeMenuCategory.fromString('desserts'), CafeMenuCategory.desserts);
    expect(CafeMenuCategory.fromString('meals'), CafeMenuCategory.meals);
    expect(CafeMenuCategory.fromString('special_items'), CafeMenuCategory.specialItems);
  });

  test('CafeOfferModel computes original value and amount saved', () {
    final offer = CafeOfferModel(
      id: 'o-1',
      cafeId: 'c-1',
      title: 'Coffee + Sandwich Combo',
      offerType: CafeOfferType.paidVoucher,
      originalValuePaise: 32000,
      pricePaise: 24900,
    );

    expect(offer.formattedOriginalValue, '₹320');
    expect(offer.formattedSavings, 'Save ₹71');
  });

  test('OutingsController fetches and parses outing places', () async {
    Uri? captured;
    final client = ApiClient(
      baseUrl: 'https://api.test',
      tokenStorage: _FakeTokenStorage(),
      httpClient: MockClient((req) async {
        captured = req.url;
        return http.Response(
          jsonEncode({
            'success': true,
            'outings': [
              {
                'id': 'out-1',
                'name': 'Ghogha Beach Sunset Point',
                'category': 'Beaches',
                'kind': 'place',
                'city': 'Bhavnagar',
                'area': 'Ghogha',
                'address': 'Ghogha Coastline',
                'latitude': 21.68,
                'longitude': 72.27,
                'rating': 4.6,
                'upcomingActivityCount': 2,
                'bestTimeToVisit': '5:30 PM - 7:00 PM',
              },
            ],
          }),
          200,
        );
      }),
    );

    final ctrl = OutingsController();
    ctrl.configureForTest(apiService: OutingsApiService(client: client));
    await ctrl.loadOutings(city: 'Bhavnagar', category: 'Beaches', filter: 'places');

    expect(captured?.path, '/api/outings');
    expect(captured?.queryParameters['category'], 'Beaches');
    expect(captured?.queryParameters['filter'], 'places');
    expect(ctrl.outings.single.name, 'Ghogha Beach Sunset Point');
    expect(ctrl.outings.single.upcomingActivityCount, 2);
  });

  testWidgets('OutingCard displays Join button when upcoming activities exist',
      (tester) async {
    const outing = OutingPlaceModel(
      id: 'out-1',
      name: 'Victoria Park',
      category: 'Parks',
      city: 'Bhavnagar',
      address: 'Victoria Park Rd',
      latitude: 21.75,
      longitude: 72.14,
      upcomingActivityCount: 3,
      rating: 4.5,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OutingCard(outing: outing, onTap: () {}),
        ),
      ),
    );

    expect(find.text('Victoria Park'), findsOneWidget);
    expect(find.text('3 Upcoming'), findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
  });

  test('OutingsController keeps empty live result instead of falling back to OutingDummyData', () async {
    final client = ApiClient(
      baseUrl: 'https://api.test',
      tokenStorage: _FakeTokenStorage(),
      httpClient: MockClient((req) async {
        return http.Response(jsonEncode({'success': true, 'outings': []}), 200);
      }),
    );

    final ctrl = OutingsController();
    ctrl.configureForTest(apiService: OutingsApiService(client: client));
    await ctrl.loadOutings(category: 'Beaches', filter: 'popular');

    expect(ctrl.outings, isEmpty);
    expect(ctrl.hasLoadedOnce, isTrue);
    expect(ctrl.errorMessage, isNull);
  });

  test('OutingsApiService fetches outing detail with reviews and submits review', () async {
    final client = ApiClient(
      baseUrl: 'https://api.test',
      tokenStorage: _FakeTokenStorage(),
      httpClient: MockClient((req) async {
        if (req.method == 'GET' && req.url.path == '/api/outings/out-9') {
          return http.Response(
            jsonEncode({
              'success': true,
              'outing': {
                'id': 'out-9',
                'name': 'Bortalav Lake',
                'category': 'Lakes',
                'city': 'Bhavnagar',
                'address': 'Gaurishankar Rd',
                'latitude': 21.75,
                'longitude': 72.11,
                'reviews': [
                  {
                    'id': 'rev-1',
                    'userName': 'Kavya',
                    'rating': 5,
                    'comment': 'Great sunset!',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (req.method == 'POST' && req.url.path == '/api/outings/out-9/reviews') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'review': {
                'id': 'rev-2',
                'userName': 'Vatsal',
                'rating': body['rating'],
                'comment': body['comment'],
              },
            }),
            201,
          );
        }
        return http.Response('{}', 404);
      }),
    );

    final api = OutingsApiService(client: client);
    final detail = await api.fetchOutingDetails('out-9');
    expect(detail, isNotNull);
    expect(detail!.reviews.single.userName, 'Kavya');

    final posted = await api.submitReview(
      outingId: 'out-9',
      rating: 4,
      comment: 'Breezy evening walk',
    );
    expect(posted, isNotNull);
    expect(posted!.rating, 4);
    expect(posted.comment, 'Breezy evening walk');
  });
}
