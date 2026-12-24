import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_assets.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../core/theme/tolii_colors.dart';
import '../core/theme/tolii_theme.dart';
import '../controllers/activities_controller.dart';
import '../controllers/auth_controller.dart';
import '../models/activity_model.dart';
import '../modules/catalog/controllers/catalog_controller.dart';
import '../modules/catalog/models/catalog_models.dart';
import '../services/deep_link_service.dart';
import '../utils/app_transitions.dart';
import '../widgets/custom_bottom_nav_bar.dart';
import '../widgets/home_discovery_sections.dart';
import '../widgets/home_google_fit_card.dart';
import '../widgets/toli_footer.dart';
import '../widgets/toli_header.dart';
import '../widgets/toli_refresh_indicator.dart';
import '../modules/cafes/views/cafes_discovery_screen.dart';
import 'activity_detail_screen.dart';
import 'community_screen.dart';
import 'create_activity_screen.dart';
import 'nearby_activities_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'venues_landing_screen.dart';

String? _formatTimeRemaining(DateTime? target) {
  if (target == null) return null;
  final diff = target.difference(DateTime.now());
  if (diff.isNegative) return null;
  if (diff.inMinutes < 1) return 'Starting now';
  if (diff.inMinutes < 60) return 'Starts in ${diff.inMinutes}m';
  if (diff.inHours < 24) {
    final mins = diff.inMinutes % 60;
    return mins > 0
        ? 'Starts in ${diff.inHours}h ${mins}m'
        : 'Starts in ${diff.inHours}h';
  }
  if (diff.inDays == 1) return 'Starts tomorrow';
  return 'Starts in ${diff.inDays}d';
}

class _SearchBarSliverDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;

  _SearchBarSliverDelegate({
    required this.child,
    this.height = 60.0,
  });

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: context.toliiBg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: child,
    );
  }

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  bool shouldRebuild(covariant _SearchBarSliverDelegate oldDelegate) {
    return oldDelegate.child != child || oldDelegate.height != height;
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  DateTime? _lastBackPressed;
  final ValueNotifier<int> _discoverSectionNotifier = ValueNotifier<int>(0);

  @override
  void dispose() {
    _discoverSectionNotifier.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    CatalogController.instance.loadCatalog();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && DeepLinkService.instance.hasPendingActivity) {
        DeepLinkService.instance.consumeAndOpenPendingActivity(context, fromLogin: true);
      }
    });
  }

  Future<void> _handleRefresh() async {
    try {
      await CatalogController.instance.loadCatalog(forceRefresh: true);
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      // Graceful error handling
    }
  }

  void _onTabTapped(int index) {
    if (index == 2) {
      _openCreateActivity();
    } else {
      setState(() {
        _currentIndex = index;
      });
    }
  }

  void _openCreateActivity() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const CreateActivityScreen(),
      ),
    );
  }

  void _openDiscoverSection(int sectionIndex) {
    _discoverSectionNotifier.value = sectionIndex;
    setState(() {
      _currentIndex = 3;
    });
  }

  void _handleRootBack(bool didPop, Object? result) {
    if (didPop) return;

    // 1. If user is on Explore / Discover / Community tab, return to Home tab (keep IndexedStack alive!)
    if (_currentIndex != 0) {
      setState(() {
        _currentIndex = 0;
      });
      return;
    }

    // 2. If already on Home root tab, require double-back within 2s to exit app
    final now = DateTime.now();
    if (_lastBackPressed == null ||
        now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
      _lastBackPressed = now;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Press back again to exit'),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      return;
    }

    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handleRootBack,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: ToliiTheme.overlayStyle(context.isDarkMode),
        child: Scaffold(
          backgroundColor: context.toliiBg,
          extendBody: true,
          body: IndexedStack(
            index: _currentIndex,
            children: [
              // Index 0: Home Tab
              _buildHomeContent(),

              // Index 1: Explore Tab
              const NearbyActivitiesScreen(),

              // Index 2: Create Action placeholder (modal pushed from "+" button)
              const SizedBox.shrink(),

              // Index 3: Discover Tab (Sports / Cafés / Outings)
              VenuesLandingScreen(sectionNotifier: _discoverSectionNotifier),

              // Index 4: Messages Tab
              const CommunityScreen(),
            ],
          ),
          bottomNavigationBar: CustomBottomNavBar(
            currentIndex: _currentIndex,
            onTap: _onTabTapped,
            onPlusPressed: _openCreateActivity,
          ),
        ),
      ),
    );
  }

  Widget _buildHomeContent() {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. FIXED TOP HEADER BAR (Always visible at the top of Home)
          Container(
            color: context.toliiBg,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: _buildHeader(),
          ),

          // 2. COORDINATED SCROLL AREA
          Expanded(
            child: ToliRefreshIndicator(
              onRefresh: _handleRefresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                slivers: [
                  // A. "What are you up for?" — Scrolls away underneath fixed header
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                      child: _buildMainTitle(),
                    ),
                  ),

                  // B. HOME SEARCH BAR — Pins directly beneath fixed Header when scrolled
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _SearchBarSliverDelegate(
                      child: _buildSearchBar(),
                      height: 60.0,
                    ),
                  ),

                  // C. UPCOMING ACTIVITY CAROUSEL (Manual-swipe horizontal peeking carousel)
                  SliverToBoxAdapter(
                    child: RepaintBoundary(
                      child: UpcomingActivityCarousel(
                        onFindOutMore: () {
                          setState(() {
                            _currentIndex = 1;
                          });
                        },
                      ),
                    ),
                  ),

                  // D. MARKETING / PROMOTIONAL BANNER CAROUSEL (Auto-scrolling peeking ad carousel)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 26),
                      child: RepaintBoundary(
                        child: MarketingBannerCarousel(
                          onExploreTap: () => _onTabTapped(1),
                          onPopularNearYouTap: () => _onTabTapped(3),
                          onHostTap: _openCreateActivity,
                        ),
                      ),
                    ),
                  ),

                  // E. REMAINING HOME FEED CONTENT (Redesigned editorial lower HomeScreen)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HomeDiscoverySections(
                            onExploreTap: () => _onTabTapped(1),
                            onDiscoverTap: () => _onTabTapped(3),
                            onDiscoverSectionTap: _openDiscoverSection,
                          ),
                          const SizedBox(height: 16),

                          // Home Bottom Footer (preserved unchanged)
                          const ToliFooter(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return ListenableBuilder(
      listenable: AuthController.instance,
      builder: (context, _) {
        final state = AuthController.instance.state;
        final firstName = state.firstName.trim();
        final dispName = state.displayName.trim();
        final name = firstName.isNotEmpty
            ? firstName
            : (dispName.isNotEmpty
                ? dispName.split(' ').first
                : 'User');
        final location = state.selectedCity.isNotEmpty
            ? state.selectedCity
            : 'Bhavnagar';

        return ToliHeader(
          title: 'Hey $name!',
          subtitle: location,
          onAvatarTap: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const ProfileScreen(),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMainTitle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'What are you up for?',
          style: AppTypography.headline.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: context.toliiTextPrimary,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Find something fun. Find your people.',
          style: AppTypography.bodySubtitle.copyWith(
            color: context.toliiTextSecondary,
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push(
          AppTransitions.searchExpandRoute(
            const SearchScreen(),
          ),
        );
      },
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
    );
  }

  Widget _buildExploreCategories() {
    return ListenableBuilder(
      listenable: CatalogController.instance,
      builder: (context, _) {
        final categories = CatalogController.instance.exploreCategories;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Explore what you love',
              style: AppTypography.headline.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 110,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: categories.length,
                separatorBuilder: (context, index) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final item = categories[index];
                  final hasRemoteIcon =
                      item.iconUrl != null && item.iconUrl!.startsWith('http');
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _currentIndex = 1;
                      });
                    },
                    child: Container(
                      width: 100,
                      height: 110,
                      decoration: BoxDecoration(
                        color: item.bgColor,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: Color(0x18000000),
                              shape: BoxShape.circle,
                            ),
                            padding: const EdgeInsets.all(8),
                            child: hasRemoteIcon
                                ? Image.network(
                                    item.iconUrl!,
                                    fit: BoxFit.contain,
                                    errorBuilder: (ctx, err, stack) => Image.asset(
                                      item.localIconAsset,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.sports_rounded,
                                        size: 24,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                  )
                                : Image.asset(
                                    item.localIconAsset,
                                    fit: BoxFit.contain,
                                    errorBuilder: (ctx, err, stack) => const Icon(
                                      Icons.sports_rounded,
                                      size: 24,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            item.name,
                            textAlign: TextAlign.center,
                            style: AppTypography.titleMedium.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: AppColors.textDark,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDiscoverActivities() {
    final activities = [
      {
        'title': 'Sports',
        'subtitle': 'Play together, compete together.',
        'image': AppAssets.sportsPng,
      },
      {
        'title': 'Hangout',
        'subtitle': 'Chill, connect, and have fun.',
        'image': AppAssets.hangOutPng,
      },
      {
        'title': 'Creative',
        'subtitle': 'Create, learn, Connect and share.',
        'image': AppAssets.creativePng,
      },
      {
        'title': 'Explore',
        'subtitle': 'Discover places and new experiences.',
        'image': AppAssets.explorePng,
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Discover activities',
          style: AppTypography.headline.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 1.22,
          ),
          itemCount: activities.length,
          itemBuilder: (context, index) {
            final item = activities[index];
            return GestureDetector(
              onTap: () {
                setState(() {
                  _currentIndex = 1;
                });
              },
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderLight, width: 1.0),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x04000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['title']!,
                      style: AppTypography.titleMedium.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item['subtitle']!,
                      style: AppTypography.caption.copyWith(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ClipRRect(
                          borderRadius: const BorderRadius.only(
                            bottomLeft: Radius.circular(17),
                            bottomRight: Radius.circular(17),
                          ),
                          child: Image.asset(
                            item['image']!,
                            height: 98,
                            cacheWidth: 280,
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomCenter,
                            errorBuilder: (ctx, err, stack) => Container(
                              height: 98,
                              alignment: Alignment.bottomCenter,
                              child: const Icon(
                                Icons.sports_rounded,
                                size: 40,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildGoogleFitCard() {
    return const HomeGoogleFitCard();
  }

  Widget _buildCafesPromoCard() {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push(
          AppTransitions.slidePageRoute(const CafesDiscoveryScreen()),
        );
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.categoryCafeBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFFED7AA),
            width: 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.local_cafe_rounded,
                color: AppColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cafés & Exclusive Offers',
                    style: AppTypography.titleMedium.copyWith(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Discover nearby cafés, explore menus & claim QR coupons',
                    style: AppTypography.caption.copyWith(
                      fontSize: 12,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPopularNearYou() {
    final venues = [
      {
        'title': 'Ahmedabad Academy',
        'subtitle': 'Sports Arena',
        'image': AppAssets.ahmedabadPng,
      },
      {
        'title': 'Aangan Badminton',
        'subtitle': '5 Professional Courts',
        'image': AppAssets.aanganBadmintonPng,
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Popular near you',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.headline.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: AppColors.textDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                HapticFeedback.lightImpact();
                _onTabTapped(3);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    Text(
                      'See all',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: venues.length,
            separatorBuilder: (context, index) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final venue = venues[index];
              return InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  HapticFeedback.lightImpact();
                  _onTabTapped(3);
                },
                child: Container(
                  width: 185,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.borderLight, width: 1.0),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x04000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(17),
                          topRight: Radius.circular(17),
                        ),
                        child: Image.asset(
                          venue['image']!,
                          height: 110,
                          width: double.infinity,
                          cacheWidth: 480,
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          errorBuilder: (ctx, err, stack) => Container(
                            height: 110,
                            color: const Color(0xFFEEF4FF),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.sports_rounded,
                              size: 40,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              venue['title']!,
                              style: AppTypography.titleMedium.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              venue['subtitle']!,
                              style: AppTypography.caption.copyWith(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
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
    );
  }
}

class UpcomingActivityCarousel extends StatefulWidget {
  final VoidCallback? onFindOutMore;

  const UpcomingActivityCarousel({
    super.key,
    this.onFindOutMore,
  });

  @override
  State<UpcomingActivityCarousel> createState() => _UpcomingActivityCarouselState();
}

class _UpcomingActivityCarouselState extends State<UpcomingActivityCarousel> {
  late final PageController _pageController;
  int _currentIndex = 200;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: 200,
      viewportFraction: 0.85,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ActivitiesController(),
      builder: (context, _) {
        final userActivities = ActivitiesController().userActivities;
        final allActivities = ActivitiesController().activities;
        final bool hasUserActivities = userActivities.isNotEmpty;
        final activities = hasUserActivities ? userActivities : allActivities.take(5).toList();

        if (activities.isEmpty) {
          return const SizedBox.shrink();
        }

        final int totalCount = activities.length;
        final int displayIndex = (_currentIndex % totalCount) + 1;
        final String sectionTitle = hasUserActivities ? "WHAT'S COMING UP" : "UPCOMING NEARBY";

        return Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            // Section Header Row: Title (Left) + Page Indicator (Right)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    sectionTitle,
                    style: AppTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                  if (totalCount > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$displayIndex/$totalCount',
                        style: AppTypography.caption.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Carousel or Single Card (Manual Swipe Only - No Timer)
            if (totalCount == 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildCard(context, activities[0], isUserJoined: hasUserActivities),
              )
            else
              SizedBox(
                height: 185,
                child: PageView.builder(
                  controller: _pageController,
                  padEnds: false,
                  physics: const BouncingScrollPhysics(),
                  itemCount: totalCount * 1000,
                  onPageChanged: (index) {
                    setState(() {
                      _currentIndex = index;
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = activities[index % totalCount];
                    return Padding(
                      padding: const EdgeInsets.only(left: 16, right: 0),
                      child: _buildCard(context, item, isUserJoined: hasUserActivities),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCard(BuildContext context, ActivityModel item, {bool isUserJoined = true}) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push(
          AppTransitions.slidePageRoute(
            ActivityDetailScreen(activity: item),
          ),
        );
      },
      child: Container(
        width: double.infinity,
        height: 185,
        decoration: BoxDecoration(
          color: context.isDarkMode
              ? context.toliiSurface
              : AppColors.heroBannerBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: context.isDarkMode
                ? context.toliiBorder
                : const Color(0xFFDBEAFE),
            width: 1.0,
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Top Section: Info (Left) + Icon Box (Right)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Badge + Time remaining pill
                      Builder(
                        builder: (_) {
                          final timeLeft = _formatTimeRemaining(item.date);
                          return Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: item.isHost
                                      ? const Color(0xFFFEF3C7)
                                      : (isUserJoined
                                          ? AppColors.badgePeachBg
                                          : const Color(0xFFDCFCE7)),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item.isHost
                                      ? 'HOSTING'
                                      : (isUserJoined ? 'JOINED' : 'OPEN TO JOIN'),
                                  style: AppTypography.caption.copyWith(
                                    color: item.isHost
                                        ? const Color(0xFFD97706)
                                        : (isUserJoined
                                            ? AppColors.badgePeachText
                                            : const Color(0xFF16A34A)),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                              if (timeLeft != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.schedule_rounded,
                                        size: 10.5,
                                        color: AppColors.primary,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        timeLeft,
                                        style: AppTypography.caption.copyWith(
                                          color: AppColors.primary,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 8),

                      // Title
                      Text(
                        item.title,
                        style: AppTypography.titleLarge.copyWith(
                          fontSize: 17,
                          color: context.toliiTextPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),

                      // Date & Time
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 13,
                            color: context.toliiPrimary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.displaySubtitle,
                              style: AppTypography.caption.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: context.toliiTextSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),

                      // Venue
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            size: 13,
                            color: context.toliiPrimary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.venueName ?? 'Bhavnagar',
                              style: AppTypography.caption.copyWith(
                                fontSize: 12,
                                color: context.toliiTextSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Icon Box Right
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: context.isDarkMode
                        ? context.toliiElevated
                        : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: context.isDarkMode
                          ? context.toliiBorder
                          : const Color(0xFFDBEAFE),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Image.asset(
                    item.iconAsset,
                    width: 32,
                    height: 32,
                    fit: BoxFit.contain,
                    errorBuilder: (ctx, err, stack) => const Icon(
                      Icons.sports_cricket_rounded,
                      color: AppColors.primary,
                      size: 28,
                    ),
                  ),
                ),
              ],
            ),

            // Bottom Section: Status & Details Link
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.people_outline_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${item.joinedPlayers}/${item.totalPlayers} Players',
                      style: AppTypography.caption.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.toliiTextPrimary,
                      ),
                    ),
                  ],
                ),
                Text(
                  item.priceText,
                  style: AppTypography.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class MarketingBannerCarousel extends StatefulWidget {
  final VoidCallback? onPopularNearYouTap;
  final VoidCallback? onExploreTap;
  final VoidCallback? onHostTap;

  const MarketingBannerCarousel({
    super.key,
    this.onPopularNearYouTap,
    this.onExploreTap,
    this.onHostTap,
  });

  @override
  State<MarketingBannerCarousel> createState() => _MarketingBannerCarouselState();
}

class _MarketingBannerCarouselState extends State<MarketingBannerCarousel> {
  late final PageController _pageController;
  Timer? _timer;
  int _currentIndex = 300;
  bool _isUserDragging = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: 300,
      viewportFraction: 0.85,
    );
    _startAutoScroll();
  }

  void _startAutoScroll() {
    _timer?.cancel();
    if (CatalogController.instance.banners.length <= 1) return;
    _timer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted || !_pageController.hasClients || _isUserDragging) return;
      final int currentPage = _pageController.page?.round() ?? _currentIndex;
      final int nextPage = currentPage + 1;
      _currentIndex = nextPage;
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  VoidCallback? _resolveTapCallback(BannerModel item) {
    final route = (item.ctaRoute ?? '').trim().toLowerCase();
    switch (route) {
      case 'tab:explore':
        return widget.onExploreTap;
      case 'tab:venues':
        return widget.onPopularNearYouTap;
      case 'action:host':
        return widget.onHostTap;
      default:
        if (item.badge.toUpperCase() == 'POPULAR NEAR YOU') {
          return widget.onPopularNearYouTap;
        }
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CatalogController.instance,
      builder: (context, _) {
        final banners = CatalogController.instance.banners;
        if (banners.isEmpty) return const SizedBox.shrink();

        final int totalCount = banners.length;
        final int activeDotIndex = _currentIndex % totalCount;

        return Column(
          children: [
            SizedBox(
              height: 175,
              child: NotificationListener<ScrollNotification>(
                onNotification: (scrollNotification) {
                  if (scrollNotification is ScrollStartNotification &&
                      scrollNotification.dragDetails != null) {
                    _isUserDragging = true;
                  } else if (scrollNotification is ScrollEndNotification) {
                    if (_isUserDragging) {
                      _isUserDragging = false;
                      _startAutoScroll();
                    }
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: _pageController,
                  padEnds: false,
                  physics: const BouncingScrollPhysics(),
                  itemCount: totalCount * 1000,
                  onPageChanged: (index) {
                    setState(() {
                      _currentIndex = index;
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = banners[index % totalCount];
                    return Padding(
                      padding: const EdgeInsets.only(left: 16, right: 0),
                      child: _buildCreativeCard(item),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Indicator Dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(totalCount, (index) {
                final bool isSelected = activeDotIndex == index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: isSelected ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCreativeCard(BannerModel item) {
    final List<Color> colors = item.gradientColors;
    final String badge = item.badge;
    final String title = item.title;
    final String subtitle = item.subtitle;
    final bool hasRemoteImage =
        item.imageUrl != null && item.imageUrl!.startsWith('http');

    final card = Container(
      width: double.infinity,
      height: 175,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          // Left Content Block
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badge,
                    style: AppTypography.caption.copyWith(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: AppTypography.titleLarge.copyWith(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    height: 1.15,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: AppTypography.caption.copyWith(
                    color: const Color(0xFFE0F2FE),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),

          // Right Artwork Container
          Container(
            width: 90,
            height: 90,
            decoration: const BoxDecoration(
              color: Color(0x20FFFFFF),
              shape: BoxShape.circle,
            ),
            padding: const EdgeInsets.all(14),
            child: hasRemoteImage
                ? Image.network(
                    item.imageUrl!,
                    cacheWidth: 240,
                    fit: BoxFit.contain,
                    errorBuilder: (ctx, err, stack) => Image.asset(
                      item.localAsset,
                      cacheWidth: 240,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.sports_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  )
                : Image.asset(
                    item.localAsset,
                    cacheWidth: 240,
                    fit: BoxFit.contain,
                    errorBuilder: (ctx, err, stack) => const Icon(
                      Icons.sports_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
          ),
        ],
      ),
    );

    final tapCallback = _resolveTapCallback(item);
    if (tapCallback != null) {
      return GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          tapCallback();
        },
        child: card,
      );
    }

    return card;
  }
}

