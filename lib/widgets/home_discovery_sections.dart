import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_assets.dart';
import '../constants/app_typography.dart';
import '../core/theme/tolii_colors.dart';
import '../models/venue_model.dart';
import '../modules/cafes/controllers/cafes_controller.dart';
import '../modules/cafes/models/cafe_models.dart';
import '../modules/cafes/views/cafe_detail_screen.dart';
import '../modules/cafes/views/cafe_offer_checkout_screen.dart';
import '../modules/cafes/views/cafes_discovery_screen.dart';
import '../modules/venues/controllers/venues_controller.dart';
import '../utils/app_transitions.dart';
import '../views/venue_detail_screen.dart';
import 'home_google_fit_card.dart';

/// Simplified, restrained lower HomeScreen content (below MarketingBannerCarousel).
/// Uses real bundled category photography (`category_sports.jpg`, `category_cafes.jpg`,
/// `category_outings.jpg`) and full semantic Light/Dark theme tokens.
class HomeDiscoverySections extends StatefulWidget {
  final VoidCallback onExploreTap;
  final VoidCallback onDiscoverTap;
  final ValueChanged<int>? onDiscoverSectionTap;

  const HomeDiscoverySections({
    super.key,
    required this.onExploreTap,
    required this.onDiscoverTap,
    this.onDiscoverSectionTap,
  });

  @override
  State<HomeDiscoverySections> createState() => _HomeDiscoverySectionsState();
}

class _HomeDiscoverySectionsState extends State<HomeDiscoverySections> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!CafesController.instance.hasLoadedOnce &&
          !CafesController.instance.isLoading) {
        CafesController.instance.loadCafes();
      }
      if (!VenuesController.instance.hasLoadedOnce &&
          !VenuesController.instance.isLoading) {
        VenuesController.instance.loadVenues();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        VenuesController.instance,
        CafesController.instance,
      ]),
      builder: (context, _) {
        final venues = VenuesController.instance.venues;
        final cafes = CafesController.instance.cafes;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Explore your interests — 3 equal real-photo cards
            _buildThreeCategoryRow(),
            const SizedBox(height: 24),

            // 2. Google Fit snapshot (existing logic, dark/light aware)
            const HomeGoogleFitCard(),
            const SizedBox(height: 26),

            // 3. TOLII Specials (Cafés & exclusive offers)
            _buildToliiSpecials(cafes),

            // 4. Popular around you (Venues & cafés)
            _buildPopularAroundYou(venues, cafes),
            const SizedBox(height: 26),

            // 5. Static editorial brand section at the bottom of Home
            _buildStaticCommunityHighlight(),
          ],
        );
      },
    );
  }

  Widget _sectionHeader(
    String title, {
    String? subtitle,
    VoidCallback? onSeeAll,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.titleLarge.copyWith(
                    color: context.toliiTextPrimary,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      fontSize: 12.5,
                      color: context.toliiTextSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onSeeAll != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.lightImpact();
                onSeeAll();
              },
              child: Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'See all',
                      style: AppTypography.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: context.toliiPrimary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: context.toliiPrimary,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. EDITORIAL BENTO LAYOUT: Full-width Sports + 2 balanced Cafés | Outings
  // ---------------------------------------------------------------------------
  Widget _buildThreeCategoryRow() {
    void openSports() {
      if (widget.onDiscoverSectionTap != null) {
        widget.onDiscoverSectionTap!(0);
      } else {
        widget.onDiscoverTap();
      }
    }

    void openCafes() {
      Navigator.of(context).push(
        AppTransitions.slidePageRoute(const CafesDiscoveryScreen()),
      );
    }

    void openOutings() {
      if (widget.onDiscoverSectionTap != null) {
        widget.onDiscoverSectionTap!(2);
      } else {
        widget.onDiscoverTap();
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Explore your interests',
          subtitle: 'Pick a vibe and step out today.',
        ),
        _PressableInterestCard(
          label: 'Sports',
          subtitle: 'Find your game. Meet your team.',
          asset: AppAssets.categorySportsJpg,
          bgColor: const Color(0xFF1E3250),
          height: 138,
          isHero: true,
          onTap: openSports,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _PressableInterestCard(
                label: 'Cafés',
                subtitle: 'Exclusive offers & spots.',
                asset: AppAssets.categoryCafesJpg,
                bgColor: const Color(0xFF3A2A1E),
                height: 126,
                onTap: openCafes,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _PressableInterestCard(
                label: 'Outings',
                subtitle: 'Walks, sunset & meetups.',
                asset: AppAssets.categoryOutingsJpg,
                bgColor: const Color(0xFF1A342A),
                height: 126,
                onTap: openOutings,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 5. Editorial CTA feature card at bottom of Home
  // ---------------------------------------------------------------------------
  Widget _buildStaticCommunityHighlight() {
    const highlights = [
      (icon: Icons.stadium_rounded, label: 'Verified venues'),
      (icon: Icons.local_offer_rounded, label: 'Café perks'),
      (icon: Icons.groups_rounded, label: 'Real meetups'),
    ];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF063E9E), Color(0xFF0B52C6)],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF063E9E).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -36,
            top: -36,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            right: 28,
            bottom: -44,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'PLAY  ·  MEET  ·  EXPLORE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Less scrolling.\nMore real-life plans.',
                  style: AppTypography.headline.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    letterSpacing: -0.5,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Book verified courts, unlock café perks, and join local squads happening around you today.',
                  style: AppTypography.bodySubtitle.copyWith(
                    fontSize: 12.5,
                    height: 1.42,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: highlights.map((h) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(h.icon, size: 13.5, color: Colors.white),
                          const SizedBox(width: 5),
                          Text(
                            h.label,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            widget.onExploreTap();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF063E9E),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Explore nearby',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            widget.onDiscoverTap();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Discover places',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. TOLII Specials (Cafés & exclusive offers)
  // ---------------------------------------------------------------------------
  Widget _buildToliiSpecials(List<CafeModel> cafes) {
    final specials = <({CafeModel cafe, CafeOfferModel offer})>[];
    for (final c in cafes) {
      for (final o in c.offers) {
        specials.add((cafe: c, offer: o));
      }
    }
    if (specials.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            'TOLII Specials',
            subtitle: 'Exclusive café offers near you.',
            onSeeAll: () => Navigator.of(context).push(
              AppTransitions.slidePageRoute(const CafesDiscoveryScreen()),
            ),
          ),
          SizedBox(
            height: 206,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: specials.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final s = specials[i];
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      AppTransitions.slidePageRoute(
                        CafeOfferCheckoutScreen(cafe: s.cafe, offer: s.offer),
                      ),
                    );
                  },
                  child: Container(
                    width: 232,
                    decoration: BoxDecoration(
                      color: context.toliiSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: context.toliiBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          children: [
                            SizedBox(
                              height: 100,
                              width: double.infinity,
                              child: Image.network(
                                s.cafe.coverImageUrl,
                                fit: BoxFit.cover,
                                cacheWidth: 520,
                                gaplessPlayback: true,
                                errorBuilder: (_, _, _) => Container(
                                  color: context.toliiPrimarySoft,
                                  child: Icon(
                                    Icons.local_cafe_rounded,
                                    color: context.toliiPrimary,
                                    size: 30,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 8,
                              left: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: context.toliiPrimary,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  s.offer.displayBadge,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.cafe.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.caption.copyWith(
                                        fontSize: 11.5,
                                        color: context.toliiTextSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      s.offer.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.titleMedium.copyWith(
                                        fontSize: 14,
                                        color: context.toliiTextPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    if (!s.offer.isFree &&
                                        s.offer.formattedOriginalValue != null) ...[
                                      Text(
                                        s.offer.formattedOriginalValue!,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: context.toliiTextMuted,
                                          decoration: TextDecoration.lineThrough,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                    ],
                                    Text(
                                      s.offer.formattedPrice,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: s.offer.isFree
                                            ? context.toliiSuccess
                                            : context.toliiPrimary,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'Claim →',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: context.toliiPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Popular around you (Venues + cafés)
  // ---------------------------------------------------------------------------
  Widget _buildPopularAroundYou(
    List<VenueModel> venues,
    List<CafeModel> cafes,
  ) {
    if (venues.isEmpty && cafes.isEmpty) return const SizedBox.shrink();

    final items = <Widget>[
      ...venues.take(3).map(_venuePlaceCard),
      ...cafes.take(2).map(_cafePlaceCard),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Popular around you',
          subtitle: 'Places worth checking out.',
          onSeeAll: widget.onDiscoverTap,
        ),
        SizedBox(
          height: 192,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => items[i],
          ),
        ),
      ],
    );
  }

  Widget _venuePlaceCard(VenueModel v) {
    final img = v.imageAssets.isNotEmpty ? v.imageAssets.first : '';
    final price = (v.startingPricePaise / 100).round();
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push(
          AppTransitions.slidePageRoute(VenueDetailScreen(venue: v)),
        );
      },
      child: _placeCardShell(
        imageUrl: img,
        title: v.name,
        subtitle: v.supportedSports.isNotEmpty ? v.supportedSports.first : v.city,
        rating: v.rating,
        priceLabel: price > 0 ? '₹$price/hr' : '',
        fallbackIcon: Icons.sports_rounded,
      ),
    );
  }

  Widget _cafePlaceCard(CafeModel c) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push(
          AppTransitions.slidePageRoute(CafeDetailScreen(cafe: c)),
        );
      },
      child: _placeCardShell(
        imageUrl: c.coverImageUrl,
        title: c.name,
        subtitle: c.displayLocation,
        rating: c.rating,
        priceLabel: c.averageCostForTwoRupees > 0
            ? '₹${c.averageCostForTwoRupees} for 2'
            : '',
        fallbackIcon: Icons.local_cafe_rounded,
      ),
    );
  }

  Widget _placeCardShell({
    required String imageUrl,
    required String title,
    required String subtitle,
    required double rating,
    required String priceLabel,
    required IconData fallbackIcon,
  }) {
    return Container(
      width: 184,
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.toliiBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 110,
            width: double.infinity,
            child: imageUrl.startsWith('http')
                ? Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    cacheWidth: 420,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => Container(
                      color: context.toliiPrimarySoft,
                      child: Icon(
                        fallbackIcon,
                        color: context.toliiPrimary,
                        size: 30,
                      ),
                    ),
                  )
                : (imageUrl.isNotEmpty
                    ? Image.asset(
                        imageUrl,
                        fit: BoxFit.cover,
                        cacheWidth: 420,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Container(
                          color: context.toliiPrimarySoft,
                          child: Icon(
                            fallbackIcon,
                            color: context.toliiPrimary,
                            size: 30,
                          ),
                        ),
                      )
                    : Container(
                        color: context.toliiPrimarySoft,
                        child: Icon(
                          fallbackIcon,
                          color: context.toliiPrimary,
                          size: 30,
                        ),
                      )),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 9, 11, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleMedium.copyWith(
                    fontSize: 13.5,
                    color: context.toliiTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    fontSize: 11.5,
                    color: context.toliiTextSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (rating > 0) ...[
                      Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: context.toliiSuccess,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        rating.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: context.toliiSuccess,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (priceLabel.isNotEmpty)
                      Expanded(
                        child: Text(
                          priceLabel,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: context.toliiPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PressableInterestCard extends StatefulWidget {
  final String label;
  final String subtitle;
  final String asset;
  final Color bgColor;
  final double height;
  final bool isHero;
  final VoidCallback onTap;

  const _PressableInterestCard({
    required this.label,
    required this.subtitle,
    required this.asset,
    required this.bgColor,
    required this.height,
    this.isHero = false,
    required this.onTap,
  });

  @override
  State<_PressableInterestCard> createState() => _PressableInterestCardState();
}

class _PressableInterestCardState extends State<_PressableInterestCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: Material(
            color: widget.bgColor,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  widget.asset,
                  fit: BoxFit.cover,
                  cacheWidth: widget.isHero ? 900 : 480,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Container(
                    color: widget.bgColor,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.explore_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: widget.isHero ? Alignment.centerLeft : Alignment.topCenter,
                      end: widget.isHero ? Alignment.centerRight : Alignment.bottomCenter,
                      stops: const [0.0, 0.55, 1.0],
                      colors: widget.isHero
                          ? [
                              Colors.black.withValues(alpha: 0.72),
                              Colors.black.withValues(alpha: 0.32),
                              Colors.black.withValues(alpha: 0.14),
                            ]
                          : [
                              Colors.black.withValues(alpha: 0.05),
                              Colors.black.withValues(alpha: 0.25),
                              Colors.black.withValues(alpha: 0.78),
                            ],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.titleLarge.copyWith(
                                fontSize: widget.isHero ? 20 : 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: widget.isHero ? 12.5 : 11,
                                fontWeight: FontWeight.w400,
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.isHero)
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: context.toliiPrimary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
