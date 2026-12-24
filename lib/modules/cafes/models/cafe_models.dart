import 'package:flutter/foundation.dart';

/// Supported café discovery categories.
class CafeCategories {
  CafeCategories._();

  static const List<String> all = [
    'All',
    'Coffee',
    'Desserts',
    'Rooftop',
    'Budget Friendly',
    'Premium',
    'Bakery',
    'Brunch',
    'Co-Working',
  ];
}

/// Supported quick filters for café discovery.
class CafeFilters {
  CafeFilters._();

  static const List<({String id, String label})> quickFilters = [
    (id: 'all', label: 'All Cafés'),
    (id: 'nearby', label: 'Nearby'),
    (id: 'popular', label: 'Popular'),
    (id: 'top_rated', label: 'Top Rated'),
    (id: 'budget_friendly', label: 'Budget Friendly'),
    (id: 'has_offers', label: 'Exclusive Offers'),
    (id: 'open_now', label: 'Open Now'),
  ];
}

enum CafeMenuCategory {
  coffee,
  tea,
  coldDrinks,
  snacks,
  pizzaBurgers,
  desserts,
  meals,
  specialItems;

  static CafeMenuCategory fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'coffee':
        return CafeMenuCategory.coffee;
      case 'tea':
      case 'chai':
        return CafeMenuCategory.tea;
      case 'cold_drinks':
      case 'colddrinks':
      case 'beverages':
      case 'drinks':
        return CafeMenuCategory.coldDrinks;
      case 'snacks':
      case 'bakery':
      case 'food':
        return CafeMenuCategory.snacks;
      case 'pizza_burgers':
      case 'pizzaburgers':
      case 'pizza':
      case 'burgers':
        return CafeMenuCategory.pizzaBurgers;
      case 'desserts':
      case 'dessert':
        return CafeMenuCategory.desserts;
      case 'meals':
      case 'combos':
      case 'combo':
        return CafeMenuCategory.meals;
      case 'special_items':
      case 'specialitems':
      case 'special':
      default:
        return CafeMenuCategory.specialItems;
    }
  }

  String get displayLabel {
    switch (this) {
      case CafeMenuCategory.coffee:
        return 'Coffee';
      case CafeMenuCategory.tea:
        return 'Tea';
      case CafeMenuCategory.coldDrinks:
        return 'Cold Drinks';
      case CafeMenuCategory.snacks:
        return 'Snacks';
      case CafeMenuCategory.pizzaBurgers:
        return 'Pizza & Burgers';
      case CafeMenuCategory.desserts:
        return 'Desserts';
      case CafeMenuCategory.meals:
        return 'Meals';
      case CafeMenuCategory.specialItems:
        return 'Special Items';
    }
  }

  String get apiValue {
    switch (this) {
      case CafeMenuCategory.coffee:
        return 'coffee';
      case CafeMenuCategory.tea:
        return 'tea';
      case CafeMenuCategory.coldDrinks:
        return 'cold_drinks';
      case CafeMenuCategory.snacks:
        return 'snacks';
      case CafeMenuCategory.pizzaBurgers:
        return 'pizza_burgers';
      case CafeMenuCategory.desserts:
        return 'desserts';
      case CafeMenuCategory.meals:
        return 'meals';
      case CafeMenuCategory.specialItems:
        return 'special_items';
    }
  }
}

enum CafeOfferType {
  percentOff,
  flatOff,
  bogo,
  freebie,
  paidVoucher;

  static CafeOfferType fromString(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'percent_off':
      case 'percentage':
        return CafeOfferType.percentOff;
      case 'flat_off':
      case 'flat':
        return CafeOfferType.flatOff;
      case 'bogo':
        return CafeOfferType.bogo;
      case 'freebie':
        return CafeOfferType.freebie;
      case 'paid_voucher':
      case 'voucher':
      default:
        return CafeOfferType.paidVoucher;
    }
  }

  String get apiValue {
    switch (this) {
      case CafeOfferType.percentOff:
        return 'percent_off';
      case CafeOfferType.flatOff:
        return 'flat_off';
      case CafeOfferType.bogo:
        return 'bogo';
      case CafeOfferType.freebie:
        return 'freebie';
      case CafeOfferType.paidVoucher:
        return 'paid_voucher';
    }
  }

  String get displayLabel {
    switch (this) {
      case CafeOfferType.percentOff:
        return '% Off';
      case CafeOfferType.flatOff:
        return 'Flat Off';
      case CafeOfferType.bogo:
        return 'Buy 1 Get 1';
      case CafeOfferType.freebie:
        return 'Free Item';
      case CafeOfferType.paidVoucher:
        return 'Voucher';
    }
  }
}

enum CafeCouponStatus {
  pendingPayment,
  active,
  redeemed,
  expired,
  cancelled,
  refunded;

  static CafeCouponStatus fromString(String? raw) {
    switch ((raw ?? '').trim().toUpperCase()) {
      case 'PENDING_PAYMENT':
      case 'PENDING':
        return CafeCouponStatus.pendingPayment;
      case 'REDEEMED':
        return CafeCouponStatus.redeemed;
      case 'EXPIRED':
        return CafeCouponStatus.expired;
      case 'CANCELLED':
        return CafeCouponStatus.cancelled;
      case 'REFUNDED':
        return CafeCouponStatus.refunded;
      case 'ACTIVE':
      default:
        return CafeCouponStatus.active;
    }
  }

  String get displayLabel {
    switch (this) {
      case CafeCouponStatus.pendingPayment:
        return 'Payment Pending';
      case CafeCouponStatus.active:
        return 'Active';
      case CafeCouponStatus.redeemed:
        return 'Redeemed';
      case CafeCouponStatus.expired:
        return 'Expired';
      case CafeCouponStatus.cancelled:
        return 'Cancelled';
      case CafeCouponStatus.refunded:
        return 'Refunded';
    }
  }
}

@immutable
class CafeModel {
  final String id;
  final String ownerUserId;
  final String name;
  final String slug;
  final String category;
  final String shortDescription;
  final String about;
  final String city;
  final String area;
  final String address;
  final double latitude;
  final double longitude;
  final String openingHours;
  final bool isOpenNow;
  final String phone;
  final String? email;
  final String? instagramHandle;
  final String? website;
  final String coverImageUrl;
  final List<String> galleryUrls;
  final List<String> facilities;
  final List<String> tags;
  final double rating;
  final int reviewCount;
  final double? distanceKm;
  final int activeOfferCount;
  final String? topOfferBadge;
  final int averageCostForTwoRupees;
  final bool isActive;
  final bool isVerified;
  final List<CafeMenuItemModel> menuItems;
  final List<CafeOfferModel> offers;
  final List<CafeReviewModel> reviews;

  const CafeModel({
    required this.id,
    this.ownerUserId = '',
    required this.name,
    this.slug = '',
    required this.category,
    this.shortDescription = '',
    this.about = '',
    required this.city,
    this.area = '',
    required this.address,
    required this.latitude,
    required this.longitude,
    this.openingHours = '',
    this.isOpenNow = true,
    this.phone = '',
    this.email,
    this.instagramHandle,
    this.website,
    this.coverImageUrl = '',
    this.galleryUrls = const [],
    this.facilities = const [],
    this.tags = const [],
    this.rating = 0.0,
    this.reviewCount = 0,
    this.distanceKm,
    this.activeOfferCount = 0,
    this.topOfferBadge,
    this.averageCostForTwoRupees = 0,
    this.isActive = true,
    this.isVerified = false,
    this.menuItems = const [],
    this.offers = const [],
    this.reviews = const [],
  });

  List<String> get effectiveGallery {
    final imgs = <String>[];
    if (coverImageUrl.trim().isNotEmpty) imgs.add(coverImageUrl.trim());
    for (final url in galleryUrls) {
      final clean = url.trim();
      if (clean.isNotEmpty && !imgs.contains(clean)) {
        imgs.add(clean);
      }
    }
    return imgs;
  }

  String get displayLocation {
    if (area.trim().isNotEmpty && city.trim().isNotEmpty) {
      return '$area, $city';
    }
    if (city.trim().isNotEmpty) return city;
    return address;
  }

  String get distanceLabel {
    if (distanceKm == null) return '';
    if (distanceKm! < 1) {
      return '${(distanceKm! * 1000).round()} m';
    }
    return '${distanceKm!.toStringAsFixed(1)} km';
  }

  factory CafeModel.fromJson(Map<String, dynamic> json) {
    final rawGallery = json['galleryUrls'] ?? json['gallery_urls'];
    final rawFacilities = json['facilities'];
    final rawTags = json['tags'];
    final rawMenu = json['menuItems'] ?? json['menu_items'];
    final rawOffers = json['offers'];
    final rawReviews = json['reviews'];

    return CafeModel(
      id: (json['id'] ?? '').toString(),
      ownerUserId: (json['ownerUserId'] ?? json['owner_user_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      category: (json['category'] ?? 'Specialty Coffee').toString(),
      shortDescription:
          (json['shortDescription'] ?? json['short_description'] ?? '').toString(),
      about: (json['about'] ?? '').toString(),
      city: (json['city'] ?? '').toString(),
      area: (json['area'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      openingHours:
          (json['openingHours'] ?? json['opening_hours'] ?? '').toString(),
      isOpenNow: json['isOpenNow'] == true || json['is_open_now'] == 1,
      phone: (json['phone'] ?? '').toString(),
      email: json['email']?.toString(),
      instagramHandle:
          (json['instagramHandle'] ?? json['instagram_handle'])?.toString(),
      website: json['website']?.toString(),
      coverImageUrl:
          (json['coverImageUrl'] ?? json['cover_image_url'] ?? '').toString(),
      galleryUrls: rawGallery is List
          ? rawGallery.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      facilities: rawFacilities is List
          ? rawFacilities.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      reviewCount: (json['reviewCount'] ?? json['review_count'] as num?)?.toInt() ?? 0,
      distanceKm: (json['distanceKm'] ?? json['distance_km'] as num?)?.toDouble(),
      activeOfferCount:
          (json['activeOfferCount'] ?? json['active_offer_count'] as num?)?.toInt() ??
              (rawOffers is List ? rawOffers.length : 0),
      topOfferBadge: (json['topOfferBadge'] ?? json['top_offer_badge'])?.toString(),
      averageCostForTwoRupees: (json['averageCostForTwoRupees'] ??
                  json['average_cost_for_two_rupees'] as num?)
              ?.toInt() ??
          0,
      isActive: json['isActive'] != false && json['is_active'] != 0,
      isVerified: json['isVerified'] == true || json['is_verified'] == 1,
      menuItems: rawMenu is List
          ? rawMenu
              .whereType<Map>()
              .map((m) => CafeMenuItemModel.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const [],
      offers: rawOffers is List
          ? rawOffers
              .whereType<Map>()
              .map((m) => CafeOfferModel.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const [],
      reviews: rawReviews is List
          ? rawReviews
              .whereType<Map>()
              .map((m) => CafeReviewModel.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const [],
    );
  }

  Map<String, dynamic> toUpdateJson() => {
        'name': name,
        'category': category,
        'shortDescription': shortDescription,
        'about': about,
        'city': city,
        'area': area,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'openingHours': openingHours,
        'phone': phone,
        if (email != null) 'email': email,
        if (instagramHandle != null) 'instagramHandle': instagramHandle,
        if (website != null) 'website': website,
        'coverImageUrl': coverImageUrl,
        'galleryUrls': galleryUrls,
        'facilities': facilities,
        'averageCostForTwoRupees': averageCostForTwoRupees,
      };
}

@immutable
class CafeMenuItemModel {
  final String id;
  final String cafeId;
  final String name;
  final String description;
  final CafeMenuCategory category;
  final int pricePaise;
  final int? discountedPricePaise;
  final String? offerLabel;
  final String? imageUrl;
  final bool isVeg;
  final bool isAvailable;
  final bool isBestseller;
  final int displayOrder;

  const CafeMenuItemModel({
    required this.id,
    required this.cafeId,
    required this.name,
    this.description = '',
    this.category = CafeMenuCategory.snacks,
    required this.pricePaise,
    this.discountedPricePaise,
    this.offerLabel,
    this.imageUrl,
    this.isVeg = true,
    this.isAvailable = true,
    this.isBestseller = false,
    this.displayOrder = 0,
  });

  bool get hasToliiDiscount =>
      discountedPricePaise != null &&
      discountedPricePaise! > 0 &&
      discountedPricePaise! < pricePaise;

  int get effectiveSavingsPaise =>
      hasToliiDiscount ? (pricePaise - discountedPricePaise!) : 0;

  String get formattedPrice => _formatPaise(pricePaise);

  String? get formattedDiscountedPrice =>
      hasToliiDiscount ? _formatPaise(discountedPricePaise!) : null;

  String? get formattedSavings =>
      hasToliiDiscount ? _formatPaise(effectiveSavingsPaise) : null;

  static String _formatPaise(int paise) {
    final rupees = paise / 100.0;
    if (rupees == rupees.roundToDouble()) {
      return '₹${rupees.round()}';
    }
    return '₹${rupees.toStringAsFixed(2)}';
  }

  factory CafeMenuItemModel.fromJson(Map<String, dynamic> json) {
    return CafeMenuItemModel(
      id: (json['id'] ?? '').toString(),
      cafeId: (json['cafeId'] ?? json['cafe_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      category: CafeMenuCategory.fromString(json['category']?.toString()),
      pricePaise: (json['pricePaise'] ?? json['price_paise'] as num?)?.toInt() ?? 0,
      discountedPricePaise: (json['discountedPricePaise'] ??
              json['discounted_price_paise'] as num?)
          ?.toInt(),
      offerLabel: (json['offerLabel'] ?? json['offer_label'])?.toString(),
      imageUrl: (json['imageUrl'] ?? json['image_url'])?.toString(),
      isVeg: json['isVeg'] != false && json['is_veg'] != 0,
      isAvailable: json['isAvailable'] != false && json['is_available'] != 0,
      isBestseller: json['isBestseller'] == true || json['is_bestseller'] == 1,
      displayOrder:
          (json['displayOrder'] ?? json['display_order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toPayload() => {
        'name': name,
        'description': description,
        'category': category.apiValue,
        'pricePaise': pricePaise,
        if (discountedPricePaise != null)
          'discountedPricePaise': discountedPricePaise,
        if (offerLabel != null && offerLabel!.trim().isNotEmpty)
          'offerLabel': offerLabel!.trim(),
        if (imageUrl != null && imageUrl!.trim().isNotEmpty)
          'imageUrl': imageUrl!.trim(),
        'isVeg': isVeg,
        'isAvailable': isAvailable,
        'isBestseller': isBestseller,
        'displayOrder': displayOrder,
      };
}

@immutable
class CafeOfferModel {
  final String id;
  final String cafeId;
  final String? cafeName;
  final String title;
  final String description;
  final String badgeText;
  final CafeOfferType offerType;
  final int discountPercent;
  final int discountFlatPaise;
  final int minBillPaise;
  final int pricePaise; // 0 = free claim, >0 = paid voucher via Razorpay
  final int originalValuePaise;
  final int maxTotalClaims;
  final int claimedCount;
  final int perUserLimit;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final String termsAndConditions;
  final bool isActive;

  const CafeOfferModel({
    required this.id,
    required this.cafeId,
    this.cafeName,
    required this.title,
    this.description = '',
    this.badgeText = '',
    this.offerType = CafeOfferType.percentOff,
    this.discountPercent = 0,
    this.discountFlatPaise = 0,
    this.minBillPaise = 0,
    this.pricePaise = 0,
    this.originalValuePaise = 0,
    this.maxTotalClaims = 0,
    this.claimedCount = 0,
    this.perUserLimit = 1,
    this.validFrom,
    this.validUntil,
    this.termsAndConditions = '',
    this.isActive = true,
  });

  bool get isFree => pricePaise <= 0;

  bool get isSoldOut => maxTotalClaims > 0 && claimedCount >= maxTotalClaims;

  int get amountSavedPaise {
    if (originalValuePaise > pricePaise && pricePaise > 0) {
      return originalValuePaise - pricePaise;
    }
    if (discountFlatPaise > 0) return discountFlatPaise;
    if (originalValuePaise > 0 && discountPercent > 0) {
      return ((originalValuePaise * discountPercent) / 100).round();
    }
    return 0;
  }

  String? get formattedOriginalValue => originalValuePaise > 0
      ? CafeMenuItemModel._formatPaise(originalValuePaise)
      : null;

  String? get formattedSavings => amountSavedPaise > 0
      ? 'Save ${CafeMenuItemModel._formatPaise(amountSavedPaise)}'
      : null;

  String get formattedPrice {
    if (isFree) return 'FREE';
    final rupees = pricePaise / 100.0;
    return rupees == rupees.roundToDouble()
        ? '₹${rupees.round()}'
        : '₹${rupees.toStringAsFixed(2)}';
  }

  String get displayBadge {
    if (badgeText.trim().isNotEmpty) return badgeText.trim();
    switch (offerType) {
      case CafeOfferType.percentOff:
        return '$discountPercent% OFF';
      case CafeOfferType.flatOff:
        return '₹${(discountFlatPaise / 100).round()} OFF';
      case CafeOfferType.bogo:
        return 'BUY 1 GET 1';
      case CafeOfferType.freebie:
        return 'FREEBIE';
      case CafeOfferType.paidVoucher:
        return originalValuePaise > pricePaise
            ? 'WORTH ₹${(originalValuePaise / 100).round()}'
            : 'EXCLUSIVE';
    }
  }

  factory CafeOfferModel.fromJson(Map<String, dynamic> json) {
    return CafeOfferModel(
      id: (json['id'] ?? '').toString(),
      cafeId: (json['cafeId'] ?? json['cafe_id'] ?? '').toString(),
      cafeName: (json['cafeName'] ?? json['cafe_name'])?.toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      badgeText: (json['badgeText'] ?? json['badge_text'] ?? '').toString(),
      offerType: CafeOfferType.fromString(
        (json['offerType'] ?? json['offer_type'])?.toString(),
      ),
      discountPercent:
          (json['discountPercent'] ?? json['discount_percent'] as num?)?.toInt() ?? 0,
      discountFlatPaise: (json['discountFlatPaise'] ??
                  json['discount_flat_paise'] as num?)
              ?.toInt() ??
          0,
      minBillPaise:
          (json['minBillPaise'] ?? json['min_bill_paise'] as num?)?.toInt() ?? 0,
      pricePaise:
          (json['pricePaise'] ?? json['price_paise'] as num?)?.toInt() ?? 0,
      originalValuePaise: (json['originalValuePaise'] ??
                  json['original_value_paise'] as num?)
              ?.toInt() ??
          0,
      maxTotalClaims:
          (json['maxTotalClaims'] ?? json['max_total_claims'] as num?)?.toInt() ?? 0,
      claimedCount:
          (json['claimedCount'] ?? json['claimed_count'] as num?)?.toInt() ?? 0,
      perUserLimit:
          (json['perUserLimit'] ?? json['per_user_limit'] as num?)?.toInt() ?? 1,
      validFrom: _parseDate(json['validFrom'] ?? json['valid_from']),
      validUntil: _parseDate(json['validUntil'] ?? json['valid_until']),
      termsAndConditions:
          (json['termsAndConditions'] ?? json['terms_and_conditions'] ?? '')
              .toString(),
      isActive: json['isActive'] != false && json['is_active'] != 0,
    );
  }

  Map<String, dynamic> toPayload() => {
        'title': title,
        'description': description,
        'badgeText': badgeText,
        'offerType': offerType.apiValue,
        'discountPercent': discountPercent,
        'discountFlatPaise': discountFlatPaise,
        'minBillPaise': minBillPaise,
        'pricePaise': pricePaise,
        'originalValuePaise': originalValuePaise,
        'maxTotalClaims': maxTotalClaims,
        'perUserLimit': perUserLimit,
        if (validFrom != null) 'validFrom': validFrom!.toUtc().toIso8601String(),
        if (validUntil != null) 'validUntil': validUntil!.toUtc().toIso8601String(),
        'termsAndConditions': termsAndConditions,
        'isActive': isActive,
      };
}

@immutable
class CafeCouponModel {
  final String id;
  final String cafeId;
  final String cafeName;
  final String cafeArea;
  final String cafeCoverImageUrl;
  final String offerId;
  final String offerTitle;
  final String offerBadge;
  final String termsAndConditions;
  final String redemptionCode;
  final String qrPayload;
  final CafeCouponStatus status;
  final int amountPaidPaise;
  final String? razorpayOrderId;
  final String? razorpayPaymentId;
  final String? userName;
  final DateTime? claimedAt;
  final DateTime? expiresAt;
  final DateTime? redeemedAt;
  final String? redeemedByStaffId;

  const CafeCouponModel({
    required this.id,
    required this.cafeId,
    required this.cafeName,
    this.cafeArea = '',
    this.cafeCoverImageUrl = '',
    required this.offerId,
    required this.offerTitle,
    this.offerBadge = '',
    this.termsAndConditions = '',
    required this.redemptionCode,
    required this.qrPayload,
    this.status = CafeCouponStatus.active,
    this.amountPaidPaise = 0,
    this.razorpayOrderId,
    this.razorpayPaymentId,
    this.userName,
    this.claimedAt,
    this.expiresAt,
    this.redeemedAt,
    this.redeemedByStaffId,
  });

  bool get isUsable => status == CafeCouponStatus.active;

  String get formattedAmountPaid {
    if (amountPaidPaise <= 0) return 'Free Claim';
    final rupees = amountPaidPaise / 100.0;
    return rupees == rupees.roundToDouble()
        ? '₹${rupees.round()} Paid'
        : '₹${rupees.toStringAsFixed(2)} Paid';
  }

  factory CafeCouponModel.fromJson(Map<String, dynamic> json) {
    final code = (json['redemptionCode'] ?? json['redemption_code'] ?? '').toString();
    final qr = (json['qrPayload'] ?? json['qr_payload'] ?? code).toString();
    return CafeCouponModel(
      id: (json['id'] ?? '').toString(),
      cafeId: (json['cafeId'] ?? json['cafe_id'] ?? '').toString(),
      cafeName: (json['cafeName'] ?? json['cafe_name'] ?? '').toString(),
      cafeArea: (json['cafeArea'] ?? json['cafe_area'] ?? '').toString(),
      cafeCoverImageUrl:
          (json['cafeCoverImageUrl'] ?? json['cafe_cover_image_url'] ?? '')
              .toString(),
      offerId: (json['offerId'] ?? json['offer_id'] ?? '').toString(),
      offerTitle: (json['offerTitle'] ?? json['offer_title'] ?? '').toString(),
      offerBadge: (json['offerBadge'] ?? json['offer_badge'] ?? '').toString(),
      termsAndConditions:
          (json['termsAndConditions'] ?? json['terms_and_conditions'] ?? '')
              .toString(),
      redemptionCode: code,
      qrPayload: qr,
      status: CafeCouponStatus.fromString(json['status']?.toString()),
      amountPaidPaise:
          (json['amountPaidPaise'] ?? json['amount_paid_paise'] as num?)?.toInt() ??
              0,
      razorpayOrderId:
          (json['razorpayOrderId'] ?? json['razorpay_order_id'])?.toString(),
      razorpayPaymentId:
          (json['razorpayPaymentId'] ?? json['razorpay_payment_id'])?.toString(),
      userName: (json['userName'] ?? json['user_name'])?.toString(),
      claimedAt: _parseDate(json['claimedAt'] ?? json['claimed_at']),
      expiresAt: _parseDate(json['expiresAt'] ?? json['expires_at']),
      redeemedAt: _parseDate(json['redeemedAt'] ?? json['redeemed_at']),
      redeemedByStaffId:
          (json['redeemedByStaffId'] ?? json['redeemed_by_staff_id'])?.toString(),
    );
  }
}

@immutable
class CafeReviewModel {
  final String id;
  final String cafeId;
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final int rating;
  final String comment;
  final DateTime? createdAt;

  const CafeReviewModel({
    required this.id,
    required this.cafeId,
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    required this.rating,
    required this.comment,
    this.createdAt,
  });

  factory CafeReviewModel.fromJson(Map<String, dynamic> json) {
    return CafeReviewModel(
      id: (json['id'] ?? '').toString(),
      cafeId: (json['cafeId'] ?? json['cafe_id'] ?? '').toString(),
      userId: (json['userId'] ?? json['user_id'] ?? '').toString(),
      userName: (json['userName'] ?? json['user_name'] ?? 'TOLII User').toString(),
      userAvatarUrl:
          (json['userAvatarUrl'] ?? json['user_avatar_url'])?.toString(),
      rating: (json['rating'] as num?)?.toInt().clamp(1, 5) ?? 5,
      comment: (json['comment'] ?? '').toString(),
      createdAt: _parseDate(json['createdAt'] ?? json['created_at']),
    );
  }
}

@immutable
class CafeOwnerSummaryModel {
  final int totalActiveOffers;
  final int totalCouponsIssued;
  final int totalCouponsRedeemed;
  final int totalRevenuePaise;
  final int totalMenuItems;

  const CafeOwnerSummaryModel({
    this.totalActiveOffers = 0,
    this.totalCouponsIssued = 0,
    this.totalCouponsRedeemed = 0,
    this.totalRevenuePaise = 0,
    this.totalMenuItems = 0,
  });

  factory CafeOwnerSummaryModel.fromJson(Map<String, dynamic> json) {
    return CafeOwnerSummaryModel(
      totalActiveOffers:
          (json['totalActiveOffers'] ?? json['total_active_offers'] as num?)
                  ?.toInt() ??
              0,
      totalCouponsIssued:
          (json['totalCouponsIssued'] ?? json['total_coupons_issued'] as num?)
                  ?.toInt() ??
              0,
      totalCouponsRedeemed: (json['totalCouponsRedeemed'] ??
                  json['total_coupons_redeemed'] as num?)
              ?.toInt() ??
          0,
      totalRevenuePaise:
          (json['totalRevenuePaise'] ?? json['total_revenue_paise'] as num?)
                  ?.toInt() ??
              0,
      totalMenuItems:
          (json['totalMenuItems'] ?? json['total_menu_items'] as num?)?.toInt() ??
              0,
    );
  }
}

/// Authoritative server response when preparing a free claim or Razorpay order.
@immutable
class CafeOfferPrepareResponse {
  final bool success;
  final String message;
  final bool isFreeClaim;
  final String? couponId;
  final int? amountPaise;
  final String currency;
  final String? razorpayOrderId;
  final String? keyId;
  final CafeCouponModel? coupon;

  const CafeOfferPrepareResponse({
    required this.success,
    required this.message,
    this.isFreeClaim = false,
    this.couponId,
    this.amountPaise,
    this.currency = 'INR',
    this.razorpayOrderId,
    this.keyId,
    this.coupon,
  });
}

@immutable
class CafeCouponActionResponse {
  final bool success;
  final String message;
  final CafeCouponModel? coupon;

  const CafeCouponActionResponse({
    required this.success,
    required this.message,
    this.coupon,
  });
}

DateTime? _parseDate(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
  final s = raw.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}
