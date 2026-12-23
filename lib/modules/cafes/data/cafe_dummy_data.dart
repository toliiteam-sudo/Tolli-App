import '../models/cafe_models.dart';

/// Local preview dummy data used when `/api/cafes` is not yet live or unreachable.
/// NOTE: Never used to fake Razorpay payments or coupon redemption verification.
class CafeDummyData {
  CafeDummyData._();

  static final List<CafeModel> sampleCafes = [
    CafeModel(
      id: 'demo-cafe-1',
      name: 'Roast & Bloom',
      slug: 'roast-and-bloom',
      category: 'Coffee',
      shortDescription:
          'Small-batch specialty coffee, pour-overs & artisanal sourdough toasts.',
      about:
          'Roast & Bloom is a cozy specialty espresso bar in the heart of Waghawadi Road. We roast single-origin Arabica beans every week and pair them with fresh bakery bites in a calm, sunlit space.',
      city: 'Bhavnagar',
      area: 'Waghawadi Road',
      address: 'Shop 4, Crescent Square, Waghawadi Road, Bhavnagar 364001',
      latitude: 21.7615,
      longitude: 72.1432,
      openingHours: '8:30 AM – 11:00 PM',
      isOpenNow: true,
      phone: '+91 98250 11223',
      email: 'hello@roastandbloom.in',
      instagramHandle: '@roastandbloom.bvn',
      coverImageUrl:
          'https://images.unsplash.com/photo-1501339847302-ac426a4a7cbb?w=900&q=80',
      galleryUrls: const [
        'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?w=900&q=80',
        'https://images.unsplash.com/photo-1554118811-1e0d58224f24?w=900&q=80',
      ],
      facilities: const ['Free Wi-Fi', 'AC Seating', 'Power Outlets', 'Parking'],
      tags: const ['Coffee', 'Premium', 'Co-Working'],
      rating: 4.8,
      reviewCount: 128,
      distanceKm: 1.2,
      activeOfferCount: 2,
      topOfferBadge: '₹10 OFF Coffee',
      averageCostForTwoRupees: 550,
      isVerified: true,
      menuItems: const [
        CafeMenuItemModel(
          id: 'm1',
          cafeId: 'demo-cafe-1',
          name: 'Iced Americano',
          description: 'Double-shot single origin espresso over crystal ice.',
          category: CafeMenuCategory.coffee,
          pricePaise: 15000,
          discountedPricePaise: 14000,
          offerLabel: '₹10 OFF',
          isVeg: true,
          isBestseller: true,
          imageUrl:
              'https://images.unsplash.com/photo-1517701550927-30cf4ba1dba5?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm2',
          cafeId: 'demo-cafe-1',
          name: 'Hazelnut Cold Latte',
          description: 'Silky micro-foam espresso infused with roasted hazelnut.',
          category: CafeMenuCategory.coffee,
          pricePaise: 21000,
          isVeg: true,
          isBestseller: true,
          imageUrl:
              'https://images.unsplash.com/photo-1461023058943-07fcbe16d735?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm3',
          cafeId: 'demo-cafe-1',
          name: 'Peach Iced Tea',
          description: 'Freshly brewed Assam tea shaken with ripe peach puree.',
          category: CafeMenuCategory.tea,
          pricePaise: 14000,
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1556679343-c7306c1976bc?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm4',
          cafeId: 'demo-cafe-1',
          name: 'Grilled Pesto Sandwich',
          description: 'Sourdough stacked with basil pesto, mozzarella & tomato.',
          category: CafeMenuCategory.snacks,
          pricePaise: 22000,
          discountedPricePaise: 19900,
          offerLabel: 'TOLII Deal',
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1528735602780-2552fd46c7af?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm5',
          cafeId: 'demo-cafe-1',
          name: 'Belgian Chocolate Brownie',
          description: 'Warm fudgy dark chocolate brownie with vanilla drizzle.',
          category: CafeMenuCategory.desserts,
          pricePaise: 18000,
          discountedPricePaise: 16000,
          offerLabel: '₹20 OFF',
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1606313564200-e75d5e30476c?w=400&q=80',
        ),
      ],
      offers: [
        CafeOfferModel(
          id: 'demo-offer-1',
          cafeId: 'demo-cafe-1',
          cafeName: 'Roast & Bloom',
          title: '₹10 Off Any Cold Coffee',
          description: 'Applicable on Iced Americano, Cold Brew & Iced Latte.',
          badgeText: '₹10 OFF',
          offerType: CafeOfferType.flatOff,
          discountFlatPaise: 1000,
          originalValuePaise: 15000,
          pricePaise: 0,
          validUntil: DateTime.now().add(const Duration(days: 14)),
          termsAndConditions: 'Valid once per user per day. Dine-in only.',
        ),
        CafeOfferModel(
          id: 'demo-offer-2',
          cafeId: 'demo-cafe-1',
          cafeName: 'Roast & Bloom',
          title: 'Coffee + Pesto Sandwich Combo',
          description: 'Any regular espresso beverage paired with Grilled Pesto Sandwich.',
          badgeText: 'COMBO DEAL',
          offerType: CafeOfferType.paidVoucher,
          originalValuePaise: 37000,
          pricePaise: 24900,
          validUntil: DateTime.now().add(const Duration(days: 21)),
          termsAndConditions: 'Show QR at counter before billing. Non-refundable.',
        ),
      ],
      reviews: [
        CafeReviewModel(
          id: 'r1',
          cafeId: 'demo-cafe-1',
          userId: 'u1',
          userName: 'Aarav Patel',
          rating: 5,
          comment: 'Best iced americano in town and great Wi-Fi to get work done.',
          createdAt: DateTime.now().subtract(const Duration(days: 3)),
        ),
        CafeReviewModel(
          id: 'r2',
          cafeId: 'demo-cafe-1',
          userId: 'u2',
          userName: 'Meera Shah',
          rating: 5,
          comment: 'The brownie + latte combo is unbeatable!',
          createdAt: DateTime.now().subtract(const Duration(days: 7)),
        ),
      ],
    ),
    CafeModel(
      id: 'demo-cafe-2',
      name: 'The Courtyard Bakery',
      slug: 'the-courtyard-bakery',
      category: 'Desserts',
      shortDescription:
          'Freshly baked croissants, cheesecakes & warm evening desserts.',
      about:
          'Hidden behind lush greenery near Kaliyabid, The Courtyard Bakery crafts small-batch French pastries, cheesecakes and signature cold drinks every morning.',
      city: 'Bhavnagar',
      area: 'Kaliyabid',
      address: '14 Green Park Society, Kaliyabid, Bhavnagar 364002',
      latitude: 21.7495,
      longitude: 72.1489,
      openingHours: '9:00 AM – 10:30 PM',
      isOpenNow: true,
      phone: '+91 98791 44556',
      instagramHandle: '@courtyardbakery.bvn',
      coverImageUrl:
          'https://images.unsplash.com/photo-1555507036-ab1f4038808a?w=900&q=80',
      galleryUrls: const [
        'https://images.unsplash.com/photo-1517433670267-08bbd4be890f?w=900&q=80',
      ],
      facilities: const ['Outdoor Seating', 'Veg Only', 'Takeaway'],
      tags: const ['Desserts', 'Bakery', 'Budget Friendly'],
      rating: 4.7,
      reviewCount: 94,
      distanceKm: 2.4,
      activeOfferCount: 1,
      topOfferBadge: '₹20 OFF Desserts',
      averageCostForTwoRupees: 400,
      isVerified: true,
      menuItems: const [
        CafeMenuItemModel(
          id: 'm6',
          cafeId: 'demo-cafe-2',
          name: 'Blueberry Cheesecake Slice',
          description: 'Creamy baked cheesecake topped with tangy blueberry compote.',
          category: CafeMenuCategory.desserts,
          pricePaise: 22000,
          discountedPricePaise: 20000,
          offerLabel: '₹20 OFF',
          isVeg: true,
          isBestseller: true,
          imageUrl:
              'https://images.unsplash.com/photo-1533134242443-d4fd215305ad?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm7',
          cafeId: 'demo-cafe-2',
          name: 'Classic Butter Croissant',
          description: 'Flaky 27-layer laminated butter croissant baked fresh.',
          category: CafeMenuCategory.snacks,
          pricePaise: 13000,
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1555507036-ab1f4038808a?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm8',
          cafeId: 'demo-cafe-2',
          name: 'Mango Thick Shake',
          description: 'Rich Alphonso mango milkshake topped with whipped cream.',
          category: CafeMenuCategory.coldDrinks,
          pricePaise: 16000,
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1572490122747-3968b75cc699?w=400&q=80',
        ),
      ],
      offers: [
        CafeOfferModel(
          id: 'demo-offer-3',
          cafeId: 'demo-cafe-2',
          cafeName: 'The Courtyard Bakery',
          title: '₹20 Off Selected Desserts',
          description: 'Enjoy ₹20 off Cheesecake, Tiramisu & Red Velvet jars.',
          badgeText: '₹20 OFF',
          offerType: CafeOfferType.flatOff,
          discountFlatPaise: 2000,
          originalValuePaise: 22000,
          pricePaise: 0,
          validUntil: DateTime.now().add(const Duration(days: 10)),
          termsAndConditions: 'Valid on dine-in orders above ₹199.',
        ),
      ],
      reviews: [
        CafeReviewModel(
          id: 'r3',
          cafeId: 'demo-cafe-2',
          userId: 'u3',
          userName: 'Diya Mehta',
          rating: 5,
          comment: 'Blueberry cheesecake melts in your mouth!',
          createdAt: DateTime.now().subtract(const Duration(days: 2)),
        ),
      ],
    ),
    CafeModel(
      id: 'demo-cafe-3',
      name: 'Skyline Rooftop Lounge',
      slug: 'skyline-rooftop-lounge',
      category: 'Rooftop',
      shortDescription:
          'Breezy rooftop hangout with wood-fired pizza, mocktails & sunset views.',
      about:
          'Overlooking Takhteshwar hill, Skyline Rooftop Lounge is Bhavnagar’s favourite evening hangout spot for groups, wood-fired pizzas, burgers, and acoustic weekends.',
      city: 'Bhavnagar',
      area: 'Takhteshwar',
      address: '5th Floor, Horizon Plaza, Takhteshwar, Bhavnagar 364001',
      latitude: 21.7582,
      longitude: 72.1476,
      openingHours: '4:00 PM – 12:00 AM',
      isOpenNow: true,
      phone: '+91 99090 77889',
      instagramHandle: '@skylinerooftop.bvn',
      coverImageUrl:
          'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?w=900&q=80',
      facilities: const ['Rooftop View', 'Group Seating', 'Live Music', 'Parking'],
      tags: const ['Rooftop', 'Premium', 'Hangouts'],
      rating: 4.6,
      reviewCount: 210,
      distanceKm: 1.9,
      activeOfferCount: 1,
      topOfferBadge: 'BUY 1 GET 1',
      averageCostForTwoRupees: 750,
      isVerified: true,
      menuItems: const [
        CafeMenuItemModel(
          id: 'm9',
          cafeId: 'demo-cafe-3',
          name: 'Margherita Wood-Fired Pizza',
          description: 'Thin crust hand-stretched dough, San Marzano sauce & basil.',
          category: CafeMenuCategory.pizzaBurgers,
          pricePaise: 32000,
          isVeg: true,
          isBestseller: true,
          imageUrl:
              'https://images.unsplash.com/photo-1574071318508-1cdbab80d002?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm10',
          cafeId: 'demo-cafe-3',
          name: 'Crispy Veg Loaded Burger',
          description: 'Double herb patty with cheddar & chipotle mayo.',
          category: CafeMenuCategory.pizzaBurgers,
          pricePaise: 19000,
          discountedPricePaise: 16000,
          offerLabel: '₹30 OFF',
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm11',
          cafeId: 'demo-cafe-3',
          name: 'Virgin Mint Mojito',
          description: 'Fresh mint, lime wedges & sparkling soda cooler.',
          category: CafeMenuCategory.coldDrinks,
          pricePaise: 15000,
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1551538827-9c037cb4f32a?w=400&q=80',
        ),
        CafeMenuItemModel(
          id: 'm12',
          cafeId: 'demo-cafe-3',
          name: 'Chef Special Pasta Bowl',
          description: 'Creamy pink sauce penne with roasted garlic bread.',
          category: CafeMenuCategory.meals,
          pricePaise: 29000,
          isVeg: true,
          imageUrl:
              'https://images.unsplash.com/photo-1621996346565-e3dbc646d9a9?w=400&q=80',
        ),
      ],
      offers: [
        CafeOfferModel(
          id: 'demo-offer-4',
          cafeId: 'demo-cafe-3',
          cafeName: 'Skyline Rooftop Lounge',
          title: 'Buy 1 Get 1 Mocktail',
          description: 'Bring a friend! Order any mocktail and get the second free.',
          badgeText: 'BUY 1 GET 1',
          offerType: CafeOfferType.bogo,
          originalValuePaise: 30000,
          pricePaise: 0,
          validUntil: DateTime.now().add(const Duration(days: 30)),
          termsAndConditions: 'Valid Monday to Friday, 4 PM – 7 PM.',
        ),
      ],
      reviews: [
        CafeReviewModel(
          id: 'r4',
          cafeId: 'demo-cafe-3',
          userId: 'u4',
          userName: 'Kabir Joshi',
          rating: 5,
          comment: 'Amazing sunset vibes with friends after cricket!',
          createdAt: DateTime.now().subtract(const Duration(days: 5)),
        ),
      ],
    ),
    CafeModel(
      id: 'demo-cafe-4',
      name: 'Chai & Chapters',
      slug: 'chai-and-chapters',
      category: 'Budget Friendly',
      shortDescription:
          'Cozy reading nook with masala chai, bun maska & pocket-friendly bites.',
      about:
          'A calm community hangout for students, readers and evening walkers. Known for kulhad masala chai, crispy bun maska and board games.',
      city: 'Bhavnagar',
      area: 'Vidhyanagar',
      address: 'Opp. Shamaldas College Gate, Vidhyanagar, Bhavnagar 364002',
      latitude: 21.7538,
      longitude: 72.1381,
      openingHours: '7:00 AM – 10:00 PM',
      isOpenNow: true,
      phone: '+91 97255 33441',
      instagramHandle: '@chaiandchapters.bvn',
      coverImageUrl:
          'https://images.unsplash.com/photo-1544787219-7f47ccb76574?w=900&q=80',
      facilities: const ['Bookshelf', 'Board Games', 'Budget Friendly'],
      tags: const ['Budget Friendly', 'Co-Working', 'Coffee'],
      rating: 4.5,
      reviewCount: 76,
      distanceKm: 3.1,
      activeOfferCount: 1,
      topOfferBadge: '₹20 OFF Combo',
      averageCostForTwoRupees: 250,
      isVerified: false,
      menuItems: const [
        CafeMenuItemModel(
          id: 'm13',
          cafeId: 'demo-cafe-4',
          name: 'Kulhad Masala Chai',
          description: 'Slow-brewed ginger cardamom tea served in clay kulhad.',
          category: CafeMenuCategory.tea,
          pricePaise: 4000,
          isVeg: true,
          isBestseller: true,
        ),
        CafeMenuItemModel(
          id: 'm14',
          cafeId: 'demo-cafe-4',
          name: 'TOLII Evening Combo',
          description: '2 Kulhad Chai + 2 Butter Bun Maska served warm.',
          category: CafeMenuCategory.specialItems,
          pricePaise: 14000,
          discountedPricePaise: 12000,
          offerLabel: 'Save ₹20',
          isVeg: true,
          isBestseller: true,
        ),
      ],
      offers: [
        CafeOfferModel(
          id: 'demo-offer-5',
          cafeId: 'demo-cafe-4',
          cafeName: 'Chai & Chapters',
          title: '20% Off Student Combos',
          description: 'Save big on our signature evening chai & snack combos.',
          badgeText: '20% OFF',
          offerType: CafeOfferType.percentOff,
          discountPercent: 20,
          originalValuePaise: 14000,
          pricePaise: 0,
          validUntil: DateTime.now().add(const Duration(days: 18)),
          termsAndConditions: 'Valid on dine-in orders only.',
        ),
      ],
    ),
  ];

  static List<CafeModel> filter({
    String category = 'All',
    String filter = 'all',
    String search = '',
  }) {
    final q = search.trim().toLowerCase();
    var list = sampleCafes.where((c) {
      final matchesCategory = category == 'All' ||
          c.category.toLowerCase() == category.toLowerCase() ||
          c.tags.any((t) => t.toLowerCase() == category.toLowerCase());
      final matchesSearch = q.isEmpty ||
          c.name.toLowerCase().contains(q) ||
          c.area.toLowerCase().contains(q) ||
          c.category.toLowerCase().contains(q) ||
          c.shortDescription.toLowerCase().contains(q) ||
          c.tags.any((t) => t.toLowerCase().contains(q));
      final matchesQuick = switch (filter) {
        'has_offers' => c.activeOfferCount > 0,
        'open_now' => c.isOpenNow,
        'budget_friendly' => c.averageCostForTwoRupees <= 450,
        _ => true,
      };
      return matchesCategory && matchesSearch && matchesQuick;
    }).toList();

    if (filter == 'top_rated') {
      list.sort((a, b) => b.rating.compareTo(a.rating));
    } else if (filter == 'nearby') {
      list.sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
    } else if (filter == 'popular') {
      list.sort((a, b) => b.reviewCount.compareTo(a.reviewCount));
    }
    return list;
  }
}
