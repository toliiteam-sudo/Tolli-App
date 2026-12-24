import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/cafe_models.dart';

/// REST client for Café Discovery, Menus, Offers, Coupons, Razorpay Payments,
/// and the separate authorized Café Owner Management Portal (`/api/cafe-owner/*`).
///
/// Security invariants:
/// - Never computes or trusts client-supplied prices/discounts.
/// - Never confirms payments locally; every paid coupon requires server-side
///   HMAC-SHA256 verification via `/api/cafe-payments/verify`.
/// - Owner endpoints require a backend-verified café owner/staff JWT role.
class CafesApiService {
  final ApiClient _client;

  CafesApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  // ---------------------------------------------------------------------------
  // Discovery & Details (Public / Optional Auth)
  // ---------------------------------------------------------------------------

  Future<List<CafeModel>> fetchCafes({
    String? city,
    String? category,
    String? search,
    String? filter,
    String? sort,
    double? lat,
    double? lng,
  }) async {
    final data = await _client.get(
      '/api/cafes',
      requiresAuth: false,
      query: {
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        if (category != null && category.trim().isNotEmpty && category != 'All')
          'category': category.trim(),
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (filter != null && filter.trim().isNotEmpty && filter != 'all')
          'filter': filter.trim(),
        if (sort != null && sort.trim().isNotEmpty) 'sort': sort.trim(),
        'lat': ?lat,
        'lng': ?lng,
      },
    );

    final raw = data['cafes'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => CafeModel.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<CafeModel?> fetchCafeDetails(String cafeId) async {
    final data = await _client.get(
      '/api/cafes/${Uri.encodeComponent(cafeId)}',
      requiresAuth: false,
    );
    final raw = data['cafe'];
    if (raw is! Map) return null;
    final merged = Map<String, dynamic>.from(raw);
    for (final key in const ['menuItems', 'offers', 'reviews']) {
      final existing = merged[key];
      final hasExisting = existing is List && existing.isNotEmpty;
      if (!hasExisting && data[key] is List) {
        merged[key] = data[key];
      }
    }
    return CafeModel.fromJson(merged);
  }

  Future<CafeReviewModel?> submitReview({
    required String cafeId,
    required int rating,
    required String comment,
  }) async {
    final data = await _client.post(
      '/api/cafes/${Uri.encodeComponent(cafeId)}/reviews',
      requiresAuth: true,
      body: {
        'rating': rating.clamp(1, 5),
        'comment': comment.trim(),
      },
    );
    final raw = data['review'];
    if (raw is! Map) return null;
    return CafeReviewModel.fromJson(Map<String, dynamic>.from(raw));
  }

  // ---------------------------------------------------------------------------
  // User Offers, Coupons & Server-Verified Razorpay Checkout
  // ---------------------------------------------------------------------------

  /// Prepares an offer claim (if server says `pricePaise == 0`) or creates an
  /// authoritative Razorpay Test Mode order on the server.
  Future<CafeOfferPrepareResponse> prepareOfferClaim({
    required String cafeId,
    required String offerId,
  }) async {
    try {
      final data = await _client.post(
        '/api/cafe-offers/${Uri.encodeComponent(offerId)}/prepare',
        requiresAuth: true,
        body: {'cafeId': cafeId},
      );

      final couponMap = data['coupon'] is Map
          ? Map<String, dynamic>.from(data['coupon'] as Map)
          : null;
      final coupon =
          couponMap != null ? CafeCouponModel.fromJson(couponMap) : null;
      final amountPaise = (data['amountPaise'] as num?)?.toInt();
      final isFreeClaim =
          data['isFreeClaim'] == true || amountPaise == 0 || coupon?.status == CafeCouponStatus.active;

      return CafeOfferPrepareResponse(
        success: true,
        message: (data['message'] as String?) ??
            (isFreeClaim
                ? 'Offer claimed! Your coupon QR is ready.'
                : 'Order created. Complete payment to unlock your coupon.'),
        isFreeClaim: isFreeClaim,
        couponId: (data['couponId'] ?? coupon?.id)?.toString(),
        amountPaise: amountPaise,
        currency: (data['currency'] as String?) ?? 'INR',
        razorpayOrderId:
            (data['razorpayOrderId'] ?? coupon?.razorpayOrderId)?.toString(),
        keyId: data['keyId']?.toString(),
        coupon: coupon,
      );
    } on ApiException catch (e) {
      return CafeOfferPrepareResponse(success: false, message: e.message);
    } catch (_) {
      return const CafeOfferPrepareResponse(
        success: false,
        message: 'Unable to reach server. Please check your internet connection.',
      );
    }
  }

  /// Sends Razorpay callback tokens to backend for constant-time HMAC-SHA256 verification.
  Future<CafeCouponActionResponse> verifyOfferPayment({
    required String couponId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    try {
      final data = await _client.post(
        '/api/cafe-payments/verify',
        requiresAuth: true,
        body: {
          'couponId': couponId,
          'razorpayOrderId': razorpayOrderId,
          'razorpayPaymentId': razorpayPaymentId,
          'razorpaySignature': razorpaySignature,
        },
      );
      final rawCoupon = data['coupon'];
      return CafeCouponActionResponse(
        success: true,
        message: (data['message'] as String?) ??
            'Payment verified! Your coupon is now active.',
        coupon: rawCoupon is Map
            ? CafeCouponModel.fromJson(Map<String, dynamic>.from(rawCoupon))
            : null,
      );
    } on ApiException catch (e) {
      return CafeCouponActionResponse(success: false, message: e.message);
    } catch (_) {
      return const CafeCouponActionResponse(
        success: false,
        message: 'Could not verify payment with server. Please check My Coupons.',
      );
    }
  }

  Future<bool> cancelPendingCoupon(String couponId) async {
    if (couponId.trim().isEmpty) return false;
    try {
      await _client.post(
        '/api/cafe-coupons/${Uri.encodeComponent(couponId)}/cancel-pending',
        requiresAuth: true,
        body: const {},
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<CafeCouponModel>> fetchMyCoupons({String? status}) async {
    final data = await _client.get(
      '/api/cafe-coupons/me',
      requiresAuth: true,
      query: {
        if (status != null && status.trim().isNotEmpty && status != 'all')
          'status': status.trim().toUpperCase(),
      },
    );
    final raw = data['coupons'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => CafeCouponModel.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Separate Authorized Café Owner / Staff Management APIs
  // ---------------------------------------------------------------------------

  Future<List<CafeModel>> fetchOwnerCafes() async {
    final data = await _client.get(
      '/api/cafe-owner/cafes',
      requiresAuth: true,
    );
    final raw = data['cafes'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => CafeModel.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<CafeOwnerSummaryModel> fetchOwnerSummary(String cafeId) async {
    final data = await _client.get(
      '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/summary',
      requiresAuth: true,
    );
    final raw = data['summary'];
    if (raw is Map) {
      return CafeOwnerSummaryModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return CafeOwnerSummaryModel.fromJson(data);
  }

  Future<CafeModel?> updateOwnerCafe(CafeModel cafe) async {
    final data = await _client.patch(
      '/api/cafe-owner/cafes/${Uri.encodeComponent(cafe.id)}',
      requiresAuth: true,
      body: cafe.toUpdateJson(),
    );
    final raw = data['cafe'];
    if (raw is! Map) return null;
    return CafeModel.fromJson(Map<String, dynamic>.from(raw));
  }

  Future<CafeMenuItemModel?> upsertMenuItem({
    required String cafeId,
    required CafeMenuItemModel item,
  }) async {
    final isNew = item.id.trim().isEmpty;
    final data = isNew
        ? await _client.post(
            '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/menu',
            requiresAuth: true,
            body: item.toPayload(),
          )
        : await _client.patch(
            '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/menu/${Uri.encodeComponent(item.id)}',
            requiresAuth: true,
            body: item.toPayload(),
          );
    final raw = data['menuItem'] ?? data['item'];
    if (raw is! Map) return null;
    return CafeMenuItemModel.fromJson(Map<String, dynamic>.from(raw));
  }

  Future<bool> deleteMenuItem({
    required String cafeId,
    required String itemId,
  }) async {
    final data = await _client.delete(
      '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/menu/${Uri.encodeComponent(itemId)}',
      requiresAuth: true,
    );
    return data['success'] == true;
  }

  Future<CafeOfferModel?> upsertOffer({
    required String cafeId,
    required CafeOfferModel offer,
  }) async {
    final isNew = offer.id.trim().isEmpty;
    final data = isNew
        ? await _client.post(
            '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/offers',
            requiresAuth: true,
            body: offer.toPayload(),
          )
        : await _client.patch(
            '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/offers/${Uri.encodeComponent(offer.id)}',
            requiresAuth: true,
            body: offer.toPayload(),
          );
    final raw = data['offer'];
    if (raw is! Map) return null;
    return CafeOfferModel.fromJson(Map<String, dynamic>.from(raw));
  }

  Future<bool> deleteOffer({
    required String cafeId,
    required String offerId,
  }) async {
    final data = await _client.delete(
      '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/offers/${Uri.encodeComponent(offerId)}',
      requiresAuth: true,
    );
    return data['success'] == true;
  }

  Future<List<CafeCouponModel>> fetchOwnerCoupons(String cafeId) async {
    final data = await _client.get(
      '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/coupons',
      requiresAuth: true,
    );
    final raw = data['coupons'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => CafeCouponModel.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  /// Verifies a coupon code/QR token without redeeming it (preview step for staff).
  Future<CafeCouponActionResponse> lookupCouponForStaff({
    required String cafeId,
    required String codeOrQr,
  }) async {
    try {
      final data = await _client.post(
        '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/coupons/verify',
        requiresAuth: true,
        body: {'code': codeOrQr.trim()},
      );
      final raw = data['coupon'];
      return CafeCouponActionResponse(
        success: true,
        message: (data['message'] as String?) ?? 'Coupon verified and valid.',
        coupon: raw is Map
            ? CafeCouponModel.fromJson(Map<String, dynamic>.from(raw))
            : null,
      );
    } on ApiException catch (e) {
      return CafeCouponActionResponse(success: false, message: e.message);
    } catch (_) {
      return const CafeCouponActionResponse(
        success: false,
        message: 'Unable to verify coupon code. Please try again.',
      );
    }
  }

  /// Atomically marks a verified coupon as REDEEMED on the backend.
  Future<CafeCouponActionResponse> redeemCouponForStaff({
    required String cafeId,
    required String codeOrQr,
  }) async {
    try {
      final data = await _client.post(
        '/api/cafe-owner/cafes/${Uri.encodeComponent(cafeId)}/coupons/redeem',
        requiresAuth: true,
        body: {'code': codeOrQr.trim()},
      );
      final raw = data['coupon'];
      return CafeCouponActionResponse(
        success: true,
        message: (data['message'] as String?) ?? 'Coupon redeemed successfully!',
        coupon: raw is Map
            ? CafeCouponModel.fromJson(Map<String, dynamic>.from(raw))
            : null,
      );
    } on ApiException catch (e) {
      return CafeCouponActionResponse(success: false, message: e.message);
    } catch (_) {
      return const CafeCouponActionResponse(
        success: false,
        message: 'Unable to redeem coupon. Please check your connection.',
      );
    }
  }
}
