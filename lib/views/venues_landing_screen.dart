import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../controllers/auth_controller.dart';
import '../models/activity_model.dart';
import '../models/venue_model.dart';
import '../modules/catalog/controllers/catalog_controller.dart';
import '../modules/venues/controllers/venues_controller.dart';
import '../utils/app_transitions.dart';
import '../widgets/filter_chips_bar.dart';
import '../widgets/toli_empty_state.dart';
import '../widgets/toli_header.dart';
import '../widgets/toli_refresh_indicator.dart';
import 'venue_detail_screen.dart';

class VenuesLandingScreen extends StatefulWidget {
  const VenuesLandingScreen({super.key});

  @override
  State<VenuesLandingScreen> createState() => _VenuesLandingScreenState();
}

class _VenuesLandingScreenState extends State<VenuesLandingScreen> {
  final TextEditingController _searchController = TextEditingController();
  final VenuesController _venuesController = VenuesController.instance;
  Timer? _searchDebounce;

  static const List<({String id, String label})> _quickFilters = [
    (id: 'all', label: 'All Venues'),
    (id: 'popular', label: 'Popular'),
    (id: 'nearby', label: 'Nearby'),
    (id: 'top_rated', label: 'Top Rated'),
    (id: 'bookable', label: 'Bookable'),
  ];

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
    CatalogController.instance.loadCatalog();
    final authState = AuthController.instance.state;
    _venuesController.loadVenues(
      city: authState.selectedCity.isNotEmpty ? authState.selectedCity : null,
      lat: authState.latitude,
      lng: authState.longitude,
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      _venuesController.setSearchQuery(val);
    });
  }

  void _openVenueDetails(VenueModel venue) {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      AppTransitions.slidePageRoute(
        VenueDetailScreen(venue: venue),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([
              _venuesController,
              CatalogController.instance,
            ]),
            builder: (context, _) {
              final sportsList = <String>[
                'All',
                ...CatalogController.instance.venueSports.map((s) => s.name),
              ];
              final selectedSport = _venuesController.selectedSport;
              final selectedFilter = _venuesController.selectedFilter;
              final venues = _venuesController.venues;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Header
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: ToliHeader(
                      title: 'Venues',
                      subtitle: 'Book courts & turf slots',
                      showAvatar: false,
                    ),
                  ),

                  // 2. Search Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                            child: TextField(
                              controller: _searchController,
                              maxLength: 100,
                              style: AppTypography.bodySubtitle.copyWith(
                                color: AppColors.textDark,
                                fontSize: 14,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Search venues, sports or locations',
                                hintStyle: AppTypography.bodySubtitle.copyWith(
                                  color: const Color(0xFF94A3B8),
                                  fontSize: 14,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                counterText: '',
                                contentPadding: EdgeInsets.zero,
                              ),
                              onChanged: _onSearchChanged,
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                _searchDebounce?.cancel();
                                _searchController.clear();
                                _venuesController.setSearchQuery('');
                              },
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // 3. Sport Selector Chips Bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: FilterChipsBar(
                      filters: sportsList.map((sport) {
                        return FilterChipModel(
                          id: sport,
                          label: sport,
                          icon: _getIconForSport(sport),
                          isSelected: selectedSport == sport,
                        );
                      }).toList(),
                      onFilterSelected: (sportId) {
                        HapticFeedback.lightImpact();
                        _venuesController.setSport(sportId);
                      },
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 3.5 Quick Sort/Filter Row
                  SizedBox(
                    height: 32,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _quickFilters.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = _quickFilters[index];
                        final isSel = selectedFilter == item.id;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            _venuesController.setFilter(item.id);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFFEEF4FF) : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSel
                                    ? AppColors.primary
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                color: isSel
                                    ? AppColors.primary
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 4. Venues List View
                  Expanded(
                    child: _buildVenuesBody(venues),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildVenuesBody(List<VenueModel> venues) {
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
        subtitle: 'Try tweaking your search or sport filter.',
        mainIcon: Icons.stadium_outlined,
        primaryCtaText: 'Reset Filters',
        onPrimaryCtaPressed: () {
          _searchDebounce?.cancel();
          _searchController.clear();
          _venuesController.resetFilters();
        },
      );
    }

    return ToliRefreshIndicator(
      onRefresh: () => _venuesController.refreshVenues(),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.of(context).padding.bottom + 100,
        ),
        itemCount: venues.length,
        itemBuilder: (context, index) => _buildVenueCard(venues[index]),
      ),
    );
  }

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
    final imageSource = venue.imageAssets.isNotEmpty ? venue.imageAssets.first : '';
    final startingPriceRupees = (venue.startingPricePaise / 100).toInt();

    return GestureDetector(
      onTap: () => _openVenueDetails(venue),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Venue Cover Image
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(19),
                    topRight: Radius.circular(19),
                  ),
                  child: _buildCoverImage(imageSource),
                ),
                // Rating Badge
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1A000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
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
                          '${venue.rating}',
                          style: AppTypography.caption.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        Text(
                          ' (${venue.reviewsCount})',
                          style: AppTypography.caption.copyWith(
                            fontSize: 11,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (venue.distanceKm != null)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xDD0F172A),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${venue.distanceKm!.toStringAsFixed(1)} km',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            // Details Container
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    venue.name,
                    style: AppTypography.titleLarge.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
                          style: AppTypography.caption.copyWith(
                            fontSize: 12.5,
                            color: const Color(0xFF64748B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Sports Chips Row
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: venue.supportedSports.map((s) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          s,
                          style: AppTypography.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Divider(color: Color(0xFFF1F5F9), height: 1),
                  const SizedBox(height: 12),

                  // Price & Action Button Row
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
                          const SizedBox(height: 1),
                          Text(
                            '₹$startingPriceRupees / hr',
                            style: AppTypography.titleMedium.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x20063E9E),
                              blurRadius: 6,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Book Slot',
                              style: AppTypography.buttonText.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 15,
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
