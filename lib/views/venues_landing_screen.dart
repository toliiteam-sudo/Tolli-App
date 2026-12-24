import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../core/theme/tolii_colors.dart';
import '../core/theme/tolii_theme.dart';
import '../controllers/activities_controller.dart';
import '../controllers/auth_controller.dart';
import '../models/activity_model.dart';
import '../models/venue_model.dart';
import '../modules/cafes/controllers/cafes_controller.dart';
import '../modules/cafes/models/cafe_models.dart';
import '../modules/cafes/views/cafe_detail_screen.dart';
import '../modules/cafes/views/cafe_offer_checkout_screen.dart';
import '../modules/cafes/views/cafes_discovery_screen.dart';
import '../modules/cafes/views/my_cafe_coupons_screen.dart';
import '../modules/cafes/widgets/cafe_card.dart';
import '../modules/catalog/controllers/catalog_controller.dart';
import '../modules/discover/widgets/discover_editorial_widgets.dart';
import '../modules/outings/controllers/outings_controller.dart';
import '../modules/outings/models/outing_models.dart';
import '../modules/outings/views/outing_detail_screen.dart';
import '../modules/outings/widgets/outing_card.dart';
import '../modules/venues/controllers/venues_controller.dart';
import '../utils/app_transitions.dart';
import '../widgets/filter_chips_bar.dart';
import '../widgets/toli_empty_state.dart';
import '../widgets/toli_header.dart';
import '../widgets/toli_refresh_indicator.dart';
import 'activity_detail_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'venue_detail_screen.dart';

class VenuesLandingScreen extends StatefulWidget {
  final ValueNotifier<int>? sectionNotifier;

  const VenuesLandingScreen({super.key, this.sectionNotifier});

  @override
  State<VenuesLandingScreen> createState() => _VenuesLandingScreenState();
}

class _VenuesLandingScreenState extends State<VenuesLandingScreen> {
  final VenuesController _venuesController = VenuesController.instance;
  final CafesController _cafesController = CafesController.instance;
  final OutingsController _outingsController = OutingsController.instance;
  int _activeSection = 0; // 0: Sports, 1: Cafés, 2: Outings

  IconData _getIconForSport(String sport) {
    switch (sport) {
      case 'Box Cricket':
        return Icons.sports_cricket_rounded;
      case 'Pickleball':
        return Icons.sports_tennis_rounded;
      case 'Badminton':
        return Icons.sports_baseball_rounded;
      case 'Football':
        return Icons.sports_soccer_rounded;
      case 'Tennis':
        return Icons.sports_tennis_rounded;
      default:
        return Icons.sports_rounded;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.sectionNotifier != null) {
      _activeSection = widget.sectionNotifier!.value;
      widget.sectionNotifier!.addListener(_onExternalSectionChange);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      CatalogController.instance.loadCatalog();
      final authState = AuthController.instance.state;
      _venuesController.loadVenues(
        city: authState.selectedCity.isNotEmpty ? authState.selectedCity : null,
        lat: authState.latitude,
        lng: authState.longitude,
      );
    });
  }

  @override
  void dispose() {
    widget.sectionNotifier?.removeListener(_onExternalSectionChange);
    super.dispose();
  }

  void _onExternalSectionChange() {
    final target = widget.sectionNotifier?.value;
    if (target != null && mounted) {
      _switchSection(target);
    }
  }

  void _switchSection(int index) {
    if (_activeSection == index) return;
    setState(() => _activeSection = index);
    if (widget.sectionNotifier != null && widget.sectionNotifier!.value != index) {
      widget.sectionNotifier!.value = index;
    }
    final authState = AuthController.instance.state;
    final city =
        authState.selectedCity.isNotEmpty ? authState.selectedCity : null;
    if (index == 1 && !_cafesController.hasLoadedOnce) {
      _cafesController.loadCafes(
        city: city,
        lat: authState.latitude,
        lng: authState.longitude,
      );
    } else if (index == 2 && !_outingsController.hasLoadedOnce) {
      _outingsController.loadOutings(
        city: city,
        lat: authState.latitude,
        lng: authState.longitude,
      );
    }
  }

  void _openSearch() {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      AppTransitions.slidePageRoute(const SearchScreen()),
    );
  }

  void _openVenueDetails(VenueModel venue) {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      AppTransitions.slidePageRoute(VenueDetailScreen(venue: venue)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ToliiTheme.overlayStyle(context.isDarkMode),
      child: Scaffold(
        backgroundColor: context.toliiBg,
        body: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([
              AuthController.instance,
              _venuesController,
              _cafesController,
              _outingsController,
              CatalogController.instance,
            ]),
            builder: (context, _) {
              final authState = AuthController.instance.state;
              final location = authState.selectedCity.isNotEmpty
                  ? authState.selectedCity
                  : 'Bhavnagar';

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Standard Page-Named Header (Hey <name> kept ONLY on Home)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: ToliHeader(
                      title: 'Discover',
                      subtitle: location,
                      showNotification: true,
                      showAvatar: true,
                      onAvatarTap: () {
                        Navigator.of(context).push(
                          AppTransitions.slidePageRoute(const ProfileScreen()),
                        );
                      },
                      customAction: _activeSection == 1
                          ? GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.of(context).push(
                                  AppTransitions.slidePageRoute(
                                    const MyCafeCouponsScreen(),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  'My Offers',
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),

                  // 1b. Subtitle Tagline
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Text(
                      'Find places, experiences and people.',
                      style: AppTypography.bodySubtitle.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),

                  // 2. Interactive Search Bar (Exact HomeScreen style & behavior)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                    child: GestureDetector(
                      onTap: _openSearch,
                      child: Container(
                        height: 48,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: context.toliiSurface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: context.toliiBorder),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x06000000),
                              blurRadius: 10,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: Color(0xFF94A3B8),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Search sports, cafés, places or activities',
                                style: AppTypography.bodySubtitle.copyWith(
                                  color: const Color(0xFF94A3B8),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 3. Refined Icon + Typography Category Selector (No photos, no heavy tiles)
                  DiscoverCategorySelector(
                    activeIndex: _activeSection,
                    onSelected: _switchSection,
                  ),

                  // 4. Single Filter Bar for Active Category (NO duplicate second row!)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: _buildSingleFilterBar(),
                  ),

                  // 5. Distinct Editorial Discovery Experience
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: _buildActiveExperience(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildSingleFilterBar() {
    if (_activeSection == 0) {
      final sportsList = <String>[
        'All',
        ...CatalogController.instance.venueSports.map((s) => s.name),
      ];
      return FilterChipsBar(
        filters: sportsList
            .map(
              (sport) => FilterChipModel(
                id: sport,
                label: sport,
                icon: _getIconForSport(sport),
                isSelected: _venuesController.selectedSport == sport,
              ),
            )
            .toList(),
        onFilterSelected: (sportId) {
          HapticFeedback.lightImpact();
          _venuesController.setSport(sportId);
        },
        onTunePressed: _openSearch,
      );
    }

    if (_activeSection == 1) {
      return FilterChipsBar(
        filters: CafeCategories.all
            .map(
              (cat) => FilterChipModel(
                id: cat,
                label: cat,
                icon: Icons.local_cafe_outlined,
                isSelected: _cafesController.selectedCategory == cat,
              ),
            )
            .toList(),
        onFilterSelected: (cat) => _cafesController.setCategory(cat),
        onTunePressed: _openSearch,
      );
    }

    return FilterChipsBar(
      filters: OutingCategories.all
          .map(
            (cat) => FilterChipModel(
              id: cat,
              label: cat,
              icon: Icons.landscape_outlined,
              isSelected: _outingsController.selectedCategory == cat,
            ),
          )
          .toList(),
      onFilterSelected: (cat) => _outingsController.setCategory(cat),
      onTunePressed: _openSearch,
    );
  }

  Widget _buildActiveExperience() {
    if (_activeSection == 0) return _buildSportsExperience();
    if (_activeSection == 1) return _buildCafesExperience();
    return _buildOutingsExperience();
  }

  // ---------------------------------------------------------------------------
  // 1. SPORTS — Editorial multi-layout discovery preserving booking
  // ---------------------------------------------------------------------------
  Widget _buildSportsExperience() {
    final venues = _venuesController.venues;
    if (_venuesController.isLoading && venues.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (_venuesController.errorMessage != null && venues.isEmpty) {
      return ToliEmptyState(
        title: 'Unable to Load Venues',
        subtitle: _venuesController.errorMessage!,
        mainIcon: Icons.wifi_off_rounded,
        primaryCtaText: 'Retry',
        onPrimaryCtaPressed: () => _venuesController.refreshVenues(),
      );
    }
    if (venues.isEmpty) {
      return ToliEmptyState(
        title: 'No Venues Found',
        subtitle: 'Try selecting another sport or clearing your filter.',
        mainIcon: Icons.stadium_outlined,
        primaryCtaText: 'Reset Filter',
        onPrimaryCtaPressed: () => _venuesController.resetFilters(),
      );
    }

    final featured = venues.take(3).toList();

    return ToliRefreshIndicator(
      onRefresh: () => _venuesController.refreshVenues(),
      child: ListView(
        key: const ValueKey('sports_exp'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.only(
          top: 4,
          bottom: MediaQuery.of(context).padding.bottom + 104,
        ),
        children: [
          // Featured Editorial Carousel
          DiscoverSectionHeader(
            title: 'Recommended for you',
            subtitle: 'Handpicked courts & turfs ready to book',
            onSeeAll: () => _venuesController.setFilter('popular'),
          ),
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: featured.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final v = featured[i];
                final price = (v.startingPricePaise / 100).round();
                return DiscoverFeaturedEditorialCard(
                  imageUrl: v.imageAssets.isNotEmpty ? v.imageAssets.first : '',
                  badge: v.rating > 0 ? '★ ${v.rating.toStringAsFixed(1)}' : 'Featured',
                  title: v.name,
                  subtitle: v.address,
                  metaRight: price > 0 ? '₹$price/hr' : '',
                  fallbackIcon: Icons.sports_rounded,
                  onTap: () => _openVenueDetails(v),
                );
              },
            ),
          ),
          const SizedBox(height: 24),

          // Full Sports Venue Cards (with existing Book Slot CTA preserved)
          const DiscoverSectionHeader(
            title: 'Popular near you',
            subtitle: 'Live availability & instant slot booking',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: venues.map(_buildVenueCard).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. CAFÉS — Today's Deals, Featured Editorial, Coffee & Desserts, All Cafés
  // ---------------------------------------------------------------------------
  Widget _buildCafesExperience() {
    final cafes = _cafesController.cafes;
    if (_cafesController.isLoading && cafes.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (cafes.isEmpty) {
      return ToliEmptyState(
        title: 'No Cafés Found',
        subtitle: 'Try selecting another café category.',
        mainIcon: Icons.local_cafe_outlined,
        primaryCtaText: 'Show All Cafés',
        onPrimaryCtaPressed: () =>
            _cafesController.loadCafes(category: 'All', filter: 'all', search: ''),
      );
    }

    // Flatten exclusive TOLII deals across loaded cafés
    final deals = <({CafeModel cafe, CafeOfferModel offer})>[];
    for (final c in cafes) {
      for (final o in c.offers) {
        deals.add((cafe: c, offer: o));
      }
    }

    final featured = cafes.take(3).toList();

    return ToliRefreshIndicator(
      onRefresh: () => _cafesController.loadCafes(),
      child: ListView(
        key: const ValueKey('cafes_exp'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.only(
          top: 4,
          bottom: MediaQuery.of(context).padding.bottom + 104,
        ),
        children: [
          // Promotional Offer Spotlight Carousel
          if (deals.isNotEmpty) ...[
            DiscoverSectionHeader(
              title: "Today's TOLII Deals",
              subtitle: 'Claim QR coupons & redeem in person',
              seeAllLabel: 'My Offers',
              onSeeAll: () => Navigator.of(context).push(
                AppTransitions.slidePageRoute(const MyCafeCouponsScreen()),
              ),
            ),
            SizedBox(
              height: 152,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: deals.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final d = deals[i];
                  return DiscoverPromoDealCard(
                    cafeName: d.cafe.name,
                    title: d.offer.title,
                    badge: d.offer.displayBadge,
                    originalPrice: d.offer.isFree ? null : d.offer.formattedOriginalValue,
                    dealPrice: d.offer.formattedPrice,
                    savingsLabel: d.offer.formattedSavings,
                    onClaimTap: () => Navigator.of(context).push(
                      AppTransitions.slidePageRoute(
                        CafeOfferCheckoutScreen(cafe: d.cafe, offer: d.offer),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Featured Cafés Editorial Carousel
          DiscoverSectionHeader(
            title: 'Featured cafés',
            subtitle: 'Curated espresso bars, bakeries & rooftops',
            onSeeAll: () => Navigator.of(context).push(
              AppTransitions.slidePageRoute(const CafesDiscoveryScreen()),
            ),
          ),
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: featured.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final c = featured[i];
                return DiscoverFeaturedEditorialCard(
                  imageUrl: c.coverImageUrl,
                  badge: c.topOfferBadge ?? c.category,
                  title: c.name,
                  subtitle: c.displayLocation,
                  metaRight: c.rating > 0 ? '★ ${c.rating.toStringAsFixed(1)}' : '',
                  fallbackIcon: Icons.local_cafe_rounded,
                  onTap: () => Navigator.of(context).push(
                    AppTransitions.slidePageRoute(CafeDetailScreen(cafe: c)),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),

          // Full Café Listing Cards
          DiscoverSectionHeader(
            title: 'Explore all cafés',
            subtitle: 'Browse menus, photos & exclusive discounts',
            onSeeAll: () => Navigator.of(context).push(
              AppTransitions.slidePageRoute(const CafesDiscoveryScreen()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: cafes
                  .map(
                    (c) => CafeCard(
                      cafe: c,
                      onTap: () => Navigator.of(context).push(
                        AppTransitions.slidePageRoute(CafeDetailScreen(cafe: c)),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. OUTINGS — Weekend Escapes, Places, Experiences & Existing Activities
  // ---------------------------------------------------------------------------
  Widget _buildOutingsExperience() {
    final outings = _outingsController.outings;
    if (_outingsController.isLoading && outings.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (_outingsController.errorMessage != null && outings.isEmpty) {
      return ToliEmptyState(
        title: 'Unable to Load Outings',
        subtitle: _outingsController.errorMessage!,
        mainIcon: Icons.wifi_off_rounded,
        primaryCtaText: 'Retry',
        onPrimaryCtaPressed: () => _outingsController.loadOutings(),
      );
    }
    if (outings.isEmpty) {
      return ToliEmptyState(
        title: 'No Outings Found',
        subtitle: 'Try another category to explore beaches, parks & meetups.',
        mainIcon: Icons.landscape_outlined,
        primaryCtaText: 'Show All Outings',
        onPrimaryCtaPressed: () =>
            _outingsController.loadOutings(category: 'All', filter: 'all', search: ''),
      );
    }

    final escapes = outings.where((o) => o.kind == 'place').toList();
    final upcomingActivities = ActivitiesController().activities.take(3).toList();

    return ToliRefreshIndicator(
      onRefresh: () => _outingsController.loadOutings(),
      child: ListView(
        key: const ValueKey('outings_exp'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.only(
          top: 4,
          bottom: MediaQuery.of(context).padding.bottom + 104,
        ),
        children: [
          // Weekend Escapes Editorial Carousel
          DiscoverSectionHeader(
            title: 'Weekend escapes',
            subtitle: 'Beaches, lakes & scenic destinations nearby',
            onSeeAll: () => _outingsController.setFilter('places'),
          ),
          SizedBox(
            height: 204,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: (escapes.isNotEmpty ? escapes : outings).length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final o = (escapes.isNotEmpty ? escapes : outings)[i];
                return DiscoverFeaturedEditorialCard(
                  imageUrl: o.coverImageUrl,
                  badge: o.category,
                  title: o.name,
                  subtitle: o.displayLocation,
                  metaRight: o.rating > 0 ? '★ ${o.rating.toStringAsFixed(1)}' : '',
                  fallbackIcon: Icons.landscape_rounded,
                  height: 204,
                  onTap: () => Navigator.of(context).push(
                    AppTransitions.slidePageRoute(OutingDetailScreen(outing: o)),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),

          // Reuses existing TOLII Activities infrastructure!
          if (upcomingActivities.isNotEmpty) ...[
            const DiscoverSectionHeader(
              title: 'Upcoming community activities',
              subtitle: 'Join existing TOLII group meetups right now',
            ),
            ...upcomingActivities.map(
              (act) => DiscoverCompactRowCard(
                imageUrl: '',
                title: act.title,
                subtitle: act.subtitle,
                tag: act.skillLevel.label,
                trailingValue: 'Join',
                fallbackIcon: Icons.groups_rounded,
                onTap: () => Navigator.of(context).push(
                  AppTransitions.slidePageRoute(ActivityDetailScreen(activity: act)),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // All Outings
          const DiscoverSectionHeader(
            title: 'Discover all outings',
            subtitle: 'Parks, sunsets, walking tracks & hangout spots',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: outings
                  .map(
                    (o) => OutingCard(
                      outing: o,
                      onTap: () => Navigator.of(context).push(
                        AppTransitions.slidePageRoute(
                          OutingDetailScreen(outing: o),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Existing Sports Venue Card (preserved verbatim for booking compatibility)
  // ---------------------------------------------------------------------------
  Widget _buildCoverImage(String imageSource) {
    Widget fallback() => Container(
          height: 160,
          width: double.infinity,
          color: const Color(0xFFEEF4FF),
          alignment: Alignment.center,
          child: const Icon(
            Icons.sports_rounded,
            size: 48,
            color: AppColors.primary,
          ),
        );

    if (imageSource.isEmpty) return fallback();
    if (isVenueNetworkImage(imageSource)) {
      return Image.network(
        imageSource,
        height: 160,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback(),
      );
    }
    return Image.asset(
      imageSource,
      height: 160,
      width: double.infinity,
      cacheWidth: 720,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback(),
    );
  }

  Widget _buildVenueCard(VenueModel venue) {
    return GestureDetector(
      onTap: () => _openVenueDetails(venue),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: context.toliiSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.toliiBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                _buildCoverImage(
                  venue.imageAssets.isNotEmpty ? venue.imageAssets.first : '',
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${venue.rating.toStringAsFixed(1)} (${venue.reviewsCount})',
                          style: AppTypography.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    venue.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleLarge.copyWith(
                      fontSize: 16.5,
                      color: context.toliiTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: Color(0xFF94A3B8),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          venue.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(
                            fontSize: 12.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: venue.supportedSports
                        .take(3)
                        .map(
                          (sport) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              sport,
                              style: AppTypography.caption.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Starts from',
                            style: AppTypography.caption.copyWith(
                              fontSize: 11,
                              color: const Color(0xFF94A3B8),
                            ),
                          ),
                          Text(
                            '₹${(venue.startingPricePaise / 100).round()} / hr',
                            style: AppTypography.titleMedium.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Book Slot',
                              style: AppTypography.buttonText.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
