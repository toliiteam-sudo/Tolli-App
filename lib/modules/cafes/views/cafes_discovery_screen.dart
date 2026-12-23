import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../core/theme/tolii_theme.dart';
import '../../../controllers/auth_controller.dart';
import '../../../models/activity_model.dart';
import '../../../utils/app_transitions.dart';
import '../../../widgets/filter_chips_bar.dart';
import '../../../widgets/toli_empty_state.dart';
import '../../../widgets/toli_refresh_indicator.dart';
import '../controllers/cafes_controller.dart';
import '../models/cafe_models.dart';
import '../widgets/cafe_card.dart';
import 'cafe_detail_screen.dart';
import 'my_cafe_coupons_screen.dart';

class CafesDiscoveryScreen extends StatefulWidget {
  const CafesDiscoveryScreen({super.key});

  @override
  State<CafesDiscoveryScreen> createState() => _CafesDiscoveryScreenState();
}

class _CafesDiscoveryScreenState extends State<CafesDiscoveryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final CafesController _controller = CafesController.instance;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    final authState = AuthController.instance.state;
    _controller.loadCafes(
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
      _controller.setSearchQuery(val);
    });
  }

  void _openCafeDetail(CafeModel cafe) {
    Navigator.of(context).push(
      AppTransitions.slidePageRoute(CafeDetailScreen(cafe: cafe)),
    );
  }

  void _openMyCoupons() {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      AppTransitions.slidePageRoute(const MyCafeCouponsScreen()),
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
            listenable: _controller,
            builder: (context, _) {
              final cafes = _controller.cafes;
              final selectedCategory = _controller.selectedCategory;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: Row(
                      children: [
                        if (Navigator.of(context).canPop())
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: GestureDetector(
                              onTap: () => Navigator.of(context).pop(),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 20,
                                  color: AppColors.textDark,
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Cafés & Offers',
                                style: AppTypography.headline.copyWith(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textDark,
                                ),
                              ),
                              Text(
                                AuthController.instance.state.selectedCity.isNotEmpty
                                    ? 'Discover great spots in ${AuthController.instance.state.selectedCity}'
                                    : 'Explore menus & exclusive deals near you',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption.copyWith(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _openMyCoupons,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.confirmation_number_outlined,
                                  size: 16,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Coupons',
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Search Bar (Unified pill style matching Home & Discover)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                    child: Container(
                      height: 48,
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
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        style: AppTypography.bodyMedium.copyWith(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Search sports, cafés, places or activities',
                          hintStyle: AppTypography.bodySubtitle.copyWith(
                            fontSize: 14,
                            color: const Color(0xFF94A3B8),
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: Color(0xFF94A3B8),
                          ),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: Color(0xFF94A3B8),
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchChanged('');
                                  },
                                )
                              : null,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Single Category Filter Bar (Removed duplicate second bar)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: FilterChipsBar(
                      filters: CafeCategories.all
                          .map(
                            (cat) => FilterChipModel(
                              id: cat,
                              label: cat,
                              icon: Icons.local_cafe_outlined,
                              isSelected: cat == selectedCategory,
                            ),
                          )
                          .toList(),
                      onFilterSelected: (cat) => _controller.setCategory(cat),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Feed
                  Expanded(
                    child: ToliRefreshIndicator(
                      onRefresh: () => _controller.loadCafes(),
                      child: _buildBody(cafes),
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

  Widget _buildBody(List<CafeModel> cafes) {
    if (_controller.isLoading && cafes.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_controller.errorMessage != null && cafes.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          ToliEmptyState(
            mainIcon: Icons.wifi_off_rounded,
            title: 'Couldn’t load cafés',
            subtitle: _controller.errorMessage!,
            primaryCtaText: 'Try Again',
            onPrimaryCtaPressed: () => _controller.loadCafes(),
          ),
        ],
      );
    }

    if (cafes.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          ToliEmptyState(
            mainIcon: Icons.local_cafe_outlined,
            title: 'No cafés found',
            subtitle: 'Try clearing your search or choosing another category.',
            primaryCtaText: 'Reset Filters',
            onPrimaryCtaPressed: () {
              _searchController.clear();
              _controller.loadCafes(category: 'All', filter: 'all', search: '');
            },
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      itemCount: cafes.length,
      itemBuilder: (context, index) {
        final cafe = cafes[index];
        return CafeCard(
          cafe: cafe,
          onTap: () => _openCafeDetail(cafe),
        );
      },
    );
  }
}
