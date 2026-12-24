import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_assets.dart';
import '../constants/app_colors.dart';
import '../controllers/auth_controller.dart';
import '../core/theme/tolii_colors.dart';
import '../core/theme/tolii_typography.dart';
import '../models/activity_model.dart';
import '../models/booking_model.dart';
import '../models/location_venue_item.dart';
import '../models/venue_model.dart';
import '../modules/activities/utils/activity_venue_matcher.dart';
import '../modules/cafes/controllers/cafes_controller.dart';
import '../modules/outings/controllers/outings_controller.dart';
import '../repositories/booking_repository.dart';
import '../repositories/venue_repository.dart';
import '../widgets/booked_venue_summary_card.dart';
import '../widgets/tolii_sliding_tabs.dart';
import 'venues_landing_screen.dart';

class SelectLocationScreen extends StatefulWidget {
  final String currentSelectedVenue;
  final String activityTitle;
  final SportCategory sportCategory;
  final String? currentBookingId;
  final Set<String> alreadyLinkedBookingIds;

  const SelectLocationScreen({
    super.key,
    required this.currentSelectedVenue,
    this.activityTitle = '',
    this.sportCategory = SportCategory.boxCricket,
    this.currentBookingId,
    this.alreadyLinkedBookingIds = const {},
  });

  @override
  State<SelectLocationScreen> createState() => _SelectLocationScreenState();
}

class _SelectLocationScreenState extends State<SelectLocationScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final VenueTargetMode _targetMode;
  late final String? _sportFilter;
  late final String? _outingFilter;

  /// For Sports: 0 = Booked Venue, 1 = Regular Location
  int _sportsTabIndex = 1;
  String _selectedFilter = 'All';
  bool _isLoading = true;

  List<LocationVenueItem> _catalogItems = [];
  List<BookingModel> _eligibleBookings = [];
  LocationVenueItem? _customVenue;
  LocationVenueItem? _selectedItem;
  BookingModel? _selectedBooking;

  final List<String> _filters = ['All', 'Top Rated'];

  @override
  void initState() {
    super.initState();
    _targetMode = ActivityVenueMatcher.resolveTargetMode(
      widget.activityTitle,
      widget.sportCategory,
    );
    _sportFilter = _targetMode == VenueTargetMode.sports
        ? ActivityVenueMatcher.resolveSportFilter(
            widget.activityTitle,
            widget.sportCategory,
          )
        : null;
    _outingFilter = _targetMode == VenueTargetMode.outings
        ? ActivityVenueMatcher.resolveOutingFilter(widget.activityTitle)
        : null;

    if (widget.currentBookingId != null && widget.currentBookingId!.isNotEmpty) {
      _sportsTabIndex = 0;
    }

    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      if (_targetMode == VenueTargetMode.sports) {
        final uid = AuthController.instance.currentUserId ?? '';
        final results = await Future.wait([
          VenueRepository()
              .getVenues(selectedSport: _sportFilter)
              .catchError((_) => <VenueModel>[]),
          uid.isNotEmpty
              ? BookingRepository().getMyBookings().catchError((_) => <BookingModel>[])
              : Future.value(<BookingModel>[]),
        ]);

        final rawVenues = results[0] as List<VenueModel>;
        final venues = ActivityVenueMatcher.filterSportsVenues(
          rawVenues,
          sportFilter: _sportFilter,
        );
        _catalogItems = [
          for (final v in venues)
            LocationVenueItem(
              id: v.id,
              venueId: v.id,
              name: v.name,
              address: v.address.isNotEmpty ? v.address : v.city,
              rating: v.rating,
              reviewsCount: v.reviewsCount,
              distance: v.distanceKm != null && v.distanceKm! > 0
                  ? '${v.distanceKm!.toStringAsFixed(1)} km'
                  : v.city,
              imageAsset: v.imageAssets.isNotEmpty ? v.imageAssets.first : AppAssets.pickleballCourtsPng,
              categoryLabel: 'Sports Venue',
              tags: v.supportedSports,
            ),
        ];

        final allBookings = results[1] as List<BookingModel>;
        _eligibleBookings = allBookings
            .where(
              (b) =>
                  ActivityVenueMatcher.isEligibleConfirmedBooking(
                    b,
                    currentUserId: uid,
                    alreadyLinkedBookingIds: widget.alreadyLinkedBookingIds,
                  ) &&
                  ActivityVenueMatcher.isBookingCompatibleWithActivity(
                    b,
                    widget.activityTitle,
                    widget.sportCategory,
                  ),
            )
            .toList();

        if (widget.currentBookingId != null) {
          for (final b in _eligibleBookings) {
            if (b.bookingId == widget.currentBookingId) {
              _selectedBooking = b;
              _sportsTabIndex = 0;
              break;
            }
          }
        }
      } else if (_targetMode == VenueTargetMode.cafes) {
        final ctrl = CafesController.instance;
        if (ctrl.cafes.isEmpty) {
          await ctrl.loadCafes();
        }
        final cafes = ActivityVenueMatcher.filterCafes(ctrl.cafes);
        _catalogItems = [
          for (final c in cafes)
            LocationVenueItem(
              id: c.id,
              venueId: c.id,
              name: c.name,
              address: c.address.isNotEmpty ? c.address : c.city,
              rating: c.rating,
              reviewsCount: c.reviewCount,
              distance: c.distanceKm != null ? '${c.distanceKm!.toStringAsFixed(1)} km' : c.city,
              imageAsset: c.coverImageUrl.isNotEmpty ? c.coverImageUrl : AppAssets.categoryCafesJpg,
              categoryLabel: 'Café',
              tags: c.tags,
            ),
        ];
      } else {
        final ctrl = OutingsController.instance;
        if (ctrl.outings.isEmpty) {
          await ctrl.loadOutings();
        }
        final outings = ActivityVenueMatcher.filterOutings(
          ctrl.outings,
          outingFilter: _outingFilter,
        );
        _catalogItems = [
          for (final o in outings)
            LocationVenueItem(
              id: o.id,
              venueId: o.id,
              name: o.name,
              address: o.address.isNotEmpty ? o.address : o.city,
              rating: o.rating,
              reviewsCount: o.reviewCount,
              distance: o.distanceKm != null ? '${o.distanceKm!.toStringAsFixed(1)} km' : o.city,
              imageAsset: o.coverImageUrl.isNotEmpty ? o.coverImageUrl : AppAssets.categoryOutingsJpg,
              categoryLabel: o.category,
              tags: o.thingsToDo,
            ),
        ];
      }

      // Match initial selected item by name or id if present.
      final query = widget.currentSelectedVenue.trim().toLowerCase();
      if (_selectedBooking == null && query.isNotEmpty) {
        for (final item in _catalogItems) {
          if (item.name.toLowerCase() == query || item.id.toLowerCase() == query) {
            _selectedItem = item;
            break;
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<LocationVenueItem> get _filteredItems {
    final query = _searchController.text.trim().toLowerCase();
    final List<LocationVenueItem> list = [];
    if (_customVenue != null) list.add(_customVenue!);
    list.addAll(_catalogItems);

    Iterable<LocationVenueItem> filtered = list;
    if (_selectedFilter == 'Top Rated') {
      filtered = filtered.where((v) => v.rating >= 4.5);
    }
    if (query.isNotEmpty) {
      filtered = filtered.where(
        (v) =>
            v.name.toLowerCase().contains(query) ||
            v.address.toLowerCase().contains(query) ||
            v.tags.any((t) => t.toLowerCase().contains(query)),
      );
    }
    return filtered.toList();
  }

  Widget _buildThumbnail(String src) {
    if (src.startsWith('http://') || src.startsWith('https://')) {
      return Image.network(
        src,
        width: 64,
        height: 64,
        cacheWidth: 180,
        cacheHeight: 180,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackThumb(),
      );
    }
    return Image.asset(
      src,
      width: 64,
      height: 64,
      cacheWidth: 180,
      cacheHeight: 180,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => _fallbackThumb(),
    );
  }

  Widget _fallbackThumb() {
    return Container(
      width: 64,
      height: 64,
      color: const Color(0xFFEFF6FF),
      child: const Icon(Icons.place_rounded, color: AppColors.primary, size: 24),
    );
  }

  void _confirmSelection() {
    HapticFeedback.mediumImpact();
    if (_targetMode == VenueTargetMode.sports && _sportsTabIndex == 0 && _selectedBooking != null) {
      final b = _selectedBooking!;
      Navigator.of(context).pop(
        LocationVenueItem(
          id: b.venueId,
          venueId: b.venueId,
          name: b.courtName.isNotEmpty ? '${b.venueName} (${b.courtName})' : b.venueName,
          address: b.venueAddress,
          rating: 5.0,
          reviewsCount: 0,
          distance: 'Booked',
          imageAsset: b.venueImageAsset,
          categoryLabel: 'Confirmed Booking',
          selectedBooking: b,
        ),
      );
      return;
    }
    if (_selectedItem != null) {
      Navigator.of(context).pop(_selectedItem);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please select a venue or location first.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sectionTitle = ActivityVenueMatcher.venueSectionLabel(
      _targetMode,
      sportFilter: _sportFilter,
    );
    final isBookedMode = _targetMode == VenueTargetMode.sports && _sportsTabIndex == 0;
    final filteredList = _filteredItems;
    final searchQuery = _searchController.text.trim();
    final hasExactMatch = filteredList.any(
      (v) => v.name.toLowerCase() == searchQuery.toLowerCase(),
    );
    final canConfirm = isBookedMode ? _selectedBooking != null : _selectedItem != null;

    return Scaffold(
      backgroundColor: context.toliiBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).pop();
          },
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: context.toliiTextPrimary,
          ),
        ),
        title: Column(
          children: [
            Text(
              'Select Location',
              style: ToliiTypography.cardTitle.copyWith(color: context.toliiTextPrimary),
            ),
            Text(
              'Showing $sectionTitle',
              style: ToliiTypography.metadata.copyWith(color: context.toliiTextSecondary),
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_targetMode == VenueTargetMode.sports)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: ToliiSlidingTabs(
                  items: [
                    ToliiTabItem(
                      label: 'Booked Venue',
                      icon: Icons.verified_outlined,
                      badgeCount: _eligibleBookings.length,
                    ),
                    const ToliiTabItem(
                      label: 'Regular Location',
                      icon: Icons.place_outlined,
                    ),
                  ],
                  activeIndex: _sportsTabIndex,
                  onSelected: (idx) {
                    setState(() => _sportsTabIndex = idx);
                  },
                ),
              ),

            if (!isBookedMode) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: context.toliiBorder),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      const Icon(Icons.search_rounded, color: AppColors.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          maxLength: 100,
                          style: ToliiTypography.inputText,
                          decoration: InputDecoration(
                            hintText: 'Search $sectionTitle or custom place',
                            hintStyle: ToliiTypography.inputHint,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            isDense: true,
                            counterText: '',
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      if (searchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          child: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF94A3B8)),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: _filters.map((filter) {
                    final selected = _selectedFilter == filter;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: selected,
                        onSelected: (_) => setState(() => _selectedFilter = filter),
                        selectedColor: AppColors.primary,
                        backgroundColor: Colors.white,
                        labelStyle: ToliiTypography.supporting.copyWith(
                          color: selected ? Colors.white : context.toliiTextPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: selected ? AppColors.primary : const Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
            ],

            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.primary),
                    )
                  : isBookedMode
                      ? _buildBookedVenuesList()
                      : _buildCatalogList(filteredList, searchQuery, hasExactMatch),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: canConfirm ? _confirmSelection : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: const Color(0xFFCBD5E1),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    isBookedMode ? 'Use Confirmed Booking' : 'Confirm Location',
                    style: ToliiTypography.primaryButton,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookedVenuesList() {
    if (_eligibleBookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFFEFF6FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.event_busy_rounded, color: AppColors.primary, size: 28),
              ),
              const SizedBox(height: 12),
              Text(
                'No eligible confirmed bookings',
                style: ToliiTypography.cardTitle.copyWith(color: context.toliiTextPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'Book a sports venue first or switch to Regular Location mode.',
                style: ToliiTypography.supporting.copyWith(color: context.toliiTextSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const VenuesLandingScreen()),
                  );
                },
                icon: const Icon(Icons.stadium_outlined, size: 18),
                label: Text('Book a Venue', style: ToliiTypography.secondaryButton),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _eligibleBookings.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final b = _eligibleBookings[index];
        final isSelected = _selectedBooking?.bookingId == b.bookingId;
        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() => _selectedBooking = b);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected ? AppColors.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: BookedVenueSummaryCard(
              booking: b,
              showLockedNotice: false,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCatalogList(
    List<LocationVenueItem> items,
    String searchQuery,
    bool hasExactMatch,
  ) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      children: [
        if (searchQuery.isNotEmpty && !hasExactMatch)
          GestureDetector(
            onTap: () {
              final custom = LocationVenueItem(
                id: 'custom_$searchQuery',
                name: searchQuery,
                address: 'Custom location',
                rating: 0,
                reviewsCount: 0,
                distance: 'Custom',
                imageAsset: AppAssets.pickleballCourtsPng,
                categoryLabel: 'Custom',
              );
              setState(() {
                _customVenue = custom;
                _selectedItem = custom;
              });
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.add_location_alt_rounded, color: Color(0xFF15803D)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Use "$searchQuery"',
                      style: ToliiTypography.cardTitle.copyWith(
                        fontSize: 14.5,
                        color: const Color(0xFF166534),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text(
                'No matching venues found for this category.',
                style: ToliiTypography.supporting.copyWith(color: context.toliiTextSecondary),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ...items.map((item) {
          final isSelected = _selectedItem?.id == item.id;
          return GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _selectedItem = item);
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? AppColors.primary : context.toliiBorder,
                  width: isSelected ? 1.8 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _buildThumbnail(item.imageAsset),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: ToliiTypography.cardTitle.copyWith(
                            fontSize: 15,
                            color: context.toliiTextPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.address,
                          style: ToliiTypography.supporting.copyWith(
                            color: context.toliiTextSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (item.categoryLabel != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item.categoryLabel!,
                                  style: ToliiTypography.metadata.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            const Spacer(),
                            if (item.rating > 0) ...[
                              const Icon(Icons.star_rounded, size: 14, color: Color(0xFFF59E0B)),
                              const SizedBox(width: 2),
                              Text(
                                item.rating.toStringAsFixed(1),
                                style: ToliiTypography.metadata.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: context.toliiTextPrimary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
