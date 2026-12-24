import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tolii/core/network/api_client.dart';
import 'package:tolii/core/storage/secure_token_storage.dart';
import 'package:tolii/modules/cafes/controllers/cafes_controller.dart';
import 'package:tolii/modules/cafes/models/cafe_models.dart';
import 'package:tolii/modules/cafes/services/cafes_api_service.dart';
import 'package:tolii/modules/cafes/widgets/cafe_card.dart';
import 'package:tolii/modules/cafes/widgets/cafe_offer_card.dart';
import 'package:tolii/modules/cafes/widgets/cafe_qr_widget.dart';

class _InMemoryTokenStorage implements TokenStorage {
  String? _access = 'test-access-token';
  String? _refresh = 'test-refresh-token';
  String? _uid = 'user-1';

  @override
  Future<void> clearSession() async {
    _access = null;
    _refresh = null;
    _uid = null;
  }

  @override
  Future<String?> getAccessToken() async => _access;

  @override
  Future<String?> getRefreshToken() async => _refresh;

  @override
  Future<String?> getUserId() async => _uid;

  @override
  Future<bool> hasSession() async => _access != null && _access!.isNotEmpty;

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String userId,
  }) async {
    _access = accessToken;
    _refresh = refreshToken;
    _uid = userId;
  }
}

void main() {
  group('Cafe models', () {
    test('parses CafeModel with nested menu, offers, and reviews', () {
      final cafe = CafeModel.fromJson({
        'id': 'cafe-1',
        'name': 'Roast & Bloom',
        'category': 'Specialty Coffee',
        'shortDescription': 'Small-batch espresso bar',
        'city': 'Bhavnagar',
        'area': 'Waghawadi Road',
        'address': '12 Waghawadi Rd, Bhavnagar',
        'latitude': 21.7645,
        'longitude': 72.1519,
        'isOpenNow': true,
        'rating': 4.7,
        'reviewCount': 42,
        'averageCostForTwoRupees': 550,
        'galleryUrls': ['https://example.com/a.jpg'],
        'facilities': ['Wi-Fi', 'AC', 'Power Outlets'],
        'menuItems': [
          {
            'id': 'm-1',
            'cafeId': 'cafe-1',
            'name': 'Iced Latte',
            'category': 'coffee',
            'pricePaise': 18000,
            'isVeg': true,
            'isBestseller': true,
          },
        ],
        'offers': [
          {
            'id': 'o-1',
            'cafeId': 'cafe-1',
            'title': '20% Off Coffee',
            'offerType': 'percent_off',
            'discountPercent': 20,
            'pricePaise': 0,
            'isActive': true,
          },
        ],
        'reviews': [
          {
            'id': 'r-1',
            'cafeId': 'cafe-1',
            'userId': 'u-1',
            'userName': 'Aarav',
            'rating': 5,
            'comment': 'Great ambience!',
          },
        ],
      });

      expect(cafe.name, 'Roast & Bloom');
      expect(cafe.displayLocation, 'Waghawadi Road, Bhavnagar');
      expect(cafe.menuItems.single.formattedPrice, '₹180');
      expect(cafe.offers.single.isFree, isTrue);
      expect(cafe.offers.single.displayBadge, '20% OFF');
      expect(cafe.reviews.single.rating, 5);
    });
  });

  group('CafesApiService & security invariants', () {
    test('fetchCafes passes search, category, filter, and coordinates', () async {
      Uri? capturedUri;
      final client = ApiClient(
        baseUrl: 'https://api.test',
        tokenStorage: _InMemoryTokenStorage(),
        httpClient: MockClient((req) async {
          capturedUri = req.url;
          return http.Response(
            jsonEncode({
              'success': true,
              'cafes': [
                {
                  'id': 'c1',
                  'name': 'Brew Lab',
                  'category': 'Bakery',
                  'city': 'Bhavnagar',
                  'address': 'Main St',
                  'latitude': 21.7,
                  'longitude': 72.1,
                },
              ],
            }),
            200,
          );
        }),
      );

      final ctrl = CafesController();
      ctrl.configureForTest(apiService: CafesApiService(client: client));
      await ctrl.loadCafes(
        city: 'Bhavnagar',
        category: 'Bakery',
        filter: 'top_rated',
        search: 'Brew',
      );

      expect(capturedUri?.path, '/api/cafes');
      expect(capturedUri?.queryParameters['category'], 'Bakery');
      expect(capturedUri?.queryParameters['sort'], 'top_rated');
      expect(capturedUri?.queryParameters['search'], 'Brew');
      expect(ctrl.cafes.single.name, 'Brew Lab');
    });

    test('loadCafes maps popular and budget_friendly filters and keeps empty server response', () async {
      final capturedUris = <Uri>[];
      final client = ApiClient(
        baseUrl: 'https://api.test',
        tokenStorage: _InMemoryTokenStorage(),
        httpClient: MockClient((req) async {
          capturedUris.add(req.url);
          return http.Response(jsonEncode({'success': true, 'cafes': []}), 200);
        }),
      );

      final ctrl = CafesController();
      ctrl.configureForTest(apiService: CafesApiService(client: client));

      await ctrl.loadCafes(filter: 'popular');
      expect(capturedUris.last.queryParameters['filter'], 'popular');
      expect(capturedUris.last.queryParameters['sort'], 'popular');
      expect(ctrl.cafes, isEmpty);

      await ctrl.loadCafes(filter: 'budget_friendly');
      expect(capturedUris.last.queryParameters['filter'], 'budget_friendly');
      expect(ctrl.cafes, isEmpty);
    });

    test('fetchCafeDetails merges top-level menuItems, offers, and reviews', () async {
      final client = ApiClient(
        baseUrl: 'https://api.test',
        tokenStorage: _InMemoryTokenStorage(),
        httpClient: MockClient((req) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'cafe': {
                'id': 'cafe-9',
                'name': 'Kettle House',
                'category': 'Coffeehouse',
                'city': 'Bhavnagar',
                'address': 'Vidyanagar',
                'latitude': 21.76,
                'longitude': 72.14,
              },
              'menuItems': [
                {
                  'id': 'm-9',
                  'cafeId': 'cafe-9',
                  'name': 'Hazelnut Frappe',
                  'pricePaise': 22000,
                  'discountedPricePaise': 17600,
                  'offerLabel': '20% OFF',
                  'category': 'coffee',
                },
              ],
              'offers': [
                {
                  'id': 'o-9',
                  'cafeId': 'cafe-9',
                  'title': 'Flat 20% Off',
                  'offerType': 'percent_off',
                  'discountPercent': 20,
                  'pricePaise': 0,
                },
              ],
              'reviews': [
                {
                  'id': 'r-9',
                  'cafeId': 'cafe-9',
                  'userId': 'u-9',
                  'userName': 'Riya',
                  'rating': 5,
                  'comment': 'Best cold brew!',
                },
              ],
            }),
            200,
          );
        }),
      );

      final api = CafesApiService(client: client);
      final cafe = await api.fetchCafeDetails('cafe-9');
      expect(cafe, isNotNull);
      expect(cafe!.menuItems.length, 1);
      expect(cafe.menuItems.single.name, 'Hazelnut Frappe');
      expect(cafe.offers.length, 1);
      expect(cafe.reviews.length, 1);

      final payload = cafe.menuItems.single.toPayload();
      expect(payload['discountedPricePaise'], 17600);
      expect(payload['offerLabel'], '20% OFF');
    });

    test('verifyOfferPayment rejects invalid signature without confirming', () async {
      final client = ApiClient(
        baseUrl: 'https://api.test',
        tokenStorage: _InMemoryTokenStorage(),
        httpClient: MockClient((req) async {
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'INVALID_SIGNATURE',
              'message': 'Payment signature mismatch.',
            }),
            400,
          );
        }),
      );

      final api = CafesApiService(client: client);
      final res = await api.verifyOfferPayment(
        couponId: 'cp-1',
        razorpayOrderId: 'order_123',
        razorpayPaymentId: 'pay_123',
        razorpaySignature: 'tampered',
      );

      expect(res.success, isFalse);
      expect(res.coupon, isNull);
      expect(res.message, contains('mismatch'));
    });

    test('prepareOfferClaim handles paid Razorpay order from server', () async {
      final client = ApiClient(
        baseUrl: 'https://api.test',
        tokenStorage: _InMemoryTokenStorage(),
        httpClient: MockClient((req) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'isFreeClaim': false,
              'couponId': 'cp-99',
              'razorpayOrderId': 'order_abc',
              'amountPaise': 9900,
              'keyId': 'rzp_test_12345',
            }),
            200,
          );
        }),
      );

      final api = CafesApiService(client: client);
      final prep = await api.prepareOfferClaim(
        cafeId: 'cafe-1',
        offerId: 'offer-paid',
      );

      expect(prep.success, isTrue);
      expect(prep.isFreeClaim, isFalse);
      expect(prep.amountPaise, 9900);
      expect(prep.razorpayOrderId, 'order_abc');
      expect(prep.keyId, 'rzp_test_12345');
    });

    test('staff redeemCouponForStaff posts code and returns REDEEMED coupon', () async {
      final client = ApiClient(
        baseUrl: 'https://api.test',
        tokenStorage: _InMemoryTokenStorage(),
        httpClient: MockClient((req) async {
          expect(req.url.path, '/api/cafe-owner/cafes/cafe-1/coupons/redeem');
          return http.Response(
            jsonEncode({
              'success': true,
              'message': 'Coupon redeemed!',
              'coupon': {
                'id': 'cp-1',
                'cafeId': 'cafe-1',
                'cafeName': 'Roast & Bloom',
                'offerId': 'o-1',
                'offerTitle': '20% Off Coffee',
                'redemptionCode': 'TOL-AB12-CD34',
                'qrPayload': 'TOLII:cp-1:sig',
                'status': 'REDEEMED',
              },
            }),
            200,
          );
        }),
      );

      final api = CafesApiService(client: client);
      final res = await api.redeemCouponForStaff(
        cafeId: 'cafe-1',
        codeOrQr: 'TOL-AB12-CD34',
      );

      expect(res.success, isTrue);
      expect(res.coupon?.status, CafeCouponStatus.redeemed);
    });
  });

  group('Cafe widgets', () {
    testWidgets('CafeCard, CafeOfferCard, and CafeQrWidget render cleanly',
        (tester) async {
      final cafe = CafeModel(
        id: 'c-1',
        name: 'Craft Roasters',
        category: 'Specialty Coffee',
        city: 'Bhavnagar',
        area: 'Takhteshwar',
        address: 'Takhteshwar Road',
        latitude: 21.76,
        longitude: 72.15,
        rating: 4.8,
        activeOfferCount: 2,
        topOfferBadge: '25% OFF',
      );
      final offer = CafeOfferModel(
        id: 'o-1',
        cafeId: 'c-1',
        title: 'Flat 25% off Specialty Brews',
        offerType: CafeOfferType.percentOff,
        discountPercent: 25,
        pricePaise: 4900,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  CafeCard(cafe: cafe, onTap: () {}),
                  CafeOfferCard(offer: offer, onClaimTap: () {}),
                  const CafeQrWidget(
                    payload: 'TOLII:cp-1:token',
                    redemptionCode: 'TOL-9X8Y-1234',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Craft Roasters'), findsOneWidget);
      expect(find.text('25% OFF'), findsNWidgets(2));
      expect(find.text('Buy ₹49'), findsOneWidget);
      expect(find.text('TOL-9X8Y-1234'), findsOneWidget);
    });
  });
}
