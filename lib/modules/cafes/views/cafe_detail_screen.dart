import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../services/deep_link_service.dart';
import '../../../utils/app_transitions.dart';
import '../../../widgets/tolii_sliding_tabs.dart';
import '../controllers/cafes_controller.dart';
import '../models/cafe_models.dart';
import '../widgets/cafe_offer_card.dart';
import 'cafe_offer_checkout_screen.dart';

class CafeDetailScreen extends StatefulWidget {
  final CafeModel cafe;

  const CafeDetailScreen({
    super.key,
    required this.cafe,
  });

  @override
  State<CafeDetailScreen> createState() => _CafeDetailScreenState();
}

class _CafeDetailScreenState extends State<CafeDetailScreen> {
  late CafeModel _cafe;
  bool _isLoadingDetail = false;
  int _activeTab = 0; // 0: Offers, 1: Menu, 2: About, 3: Reviews
  int _galleryIndex = 0;
  String _selectedMenuCategory = 'All';

  @override
  void initState() {
    super.initState();
    _cafe = widget.cafe;
    _fetchFullDetails();
  }

  Future<void> _fetchFullDetails() async {
    setState(() => _isLoadingDetail = true);
    try {
      final full = await CafesController.instance.api.fetchCafeDetails(_cafe.id);
      if (mounted && full != null) {
        setState(() => _cafe = full);
      }
    } catch (_) {
      // Keep summary card data if offline/error
    } finally {
      if (mounted) setState(() => _isLoadingDetail = false);
    }
  }

  Future<void> _openDirections() async {
    HapticFeedback.lightImpact();
    final opened = await DeepLinkService.openInGoogleMaps(
      latitude: _cafe.latitude,
      longitude: _cafe.longitude,
      label: _cafe.name,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open Google Maps for ${_cafe.address}'),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openOfferCheckout(CafeOfferModel offer) {
    Navigator.of(context).push(
      AppTransitions.slidePageRoute(
        CafeOfferCheckoutScreen(cafe: _cafe, offer: offer),
      ),
    );
  }

  void _openWriteReviewSheet() {
    int selectedRating = 5;
    final commentCtrl = TextEditingController();
    bool submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rate ${_cafe.name}',
                  style: AppTypography.titleLarge.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final star = i + 1;
                    return IconButton(
                      onPressed: () => setSheetState(() => selectedRating = star),
                      icon: Icon(
                        star <= selectedRating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 36,
                        color: const Color(0xFFF59E0B),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: commentCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Share what you loved about the coffee, vibe or service...',
                    hintStyle: AppTypography.caption.copyWith(
                      color: const Color(0xFF94A3B8),
                    ),
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: context.toliiBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: context.toliiBorder),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            if (commentCtrl.text.trim().isEmpty) return;
                            setSheetState(() => submitting = true);
                            try {
                              final review = await CafesController.instance.api
                                  .submitReview(
                                cafeId: _cafe.id,
                                rating: selectedRating,
                                comment: commentCtrl.text.trim(),
                              );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              if (review != null && mounted) {
                                await _fetchFullDetails();
                              }
                            } catch (e) {
                              setSheetState(() => submitting = false);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to submit review: $e'),
                                    backgroundColor: AppColors.errorRed,
                                  ),
                                );
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text('Submit Review', style: AppTypography.buttonText),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gallery = _cafe.effectiveGallery;

    return Scaffold(
      backgroundColor: context.toliiBg,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // Photo Gallery Header
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            backgroundColor: AppColors.primary,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  decoration: BoxDecoration(
                    color: context.toliiSurface.withValues(alpha: 0.92),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.arrow_back_rounded,
                    color: context.toliiTextPrimary,
                    size: 20,
                  ),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (gallery.isEmpty)
                    Container(
                      color: AppColors.categoryCafeBg,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.local_cafe_rounded,
                        size: 64,
                        color: Color(0xFFEA580C),
                      ),
                    )
                  else
                    PageView.builder(
                      itemCount: gallery.length,
                      onPageChanged: (i) => setState(() => _galleryIndex = i),
                      itemBuilder: (context, index) => Image.network(
                        gallery[index],
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: AppColors.categoryCafeBg,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.local_cafe_rounded,
                            size: 64,
                            color: Color(0xFFEA580C),
                          ),
                        ),
                      ),
                    ),
                  if (gallery.length > 1)
                    Positioned(
                      bottom: 14,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(gallery.length, (i) {
                          final active = i == _galleryIndex;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: active ? 18 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: active
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          );
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Summary Header Card
          SliverToBoxAdapter(
            child: Container(
              color: context.toliiSurface,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _cafe.name,
                              style: AppTypography.headline.copyWith(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: context.toliiTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_cafe.category} • ${_cafe.displayLocation}',
                              style: AppTypography.caption.copyWith(
                                fontSize: 13,
                                color: context.toliiTextSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Color(0xFF059669),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              _cafe.rating > 0
                                  ? _cafe.rating.toStringAsFixed(1)
                                  : 'New',
                              style: AppTypography.titleMedium.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF047857),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _cafe.isOpenNow
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _cafe.isOpenNow ? 'Open Now' : 'Closed',
                          style: AppTypography.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _cafe.isOpenNow
                                ? const Color(0xFF047857)
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                      if (_cafe.openingHours.trim().isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _cafe.openingHours,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(
                              fontSize: 12,
                              color: context.toliiTextSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Quick Action Buttons (Directions + Call/Copy + Instagram)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _openDirections,
                        icon: const Icon(Icons.directions_rounded, size: 18),
                        label: const Text('Directions'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: BorderSide(
                            color: AppColors.primary.withValues(alpha: 0.35),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      if (_cafe.phone.trim().isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () async {
                            HapticFeedback.lightImpact();
                            final messenger = ScaffoldMessenger.of(context);
                            final ok = await DeepLinkService.openPhoneDialer(_cafe.phone);
                            if (!ok && mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('Could not start call to ${_cafe.phone}'),
                                  backgroundColor: AppColors.primary,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.call_rounded, size: 18),
                          label: const Text('Call'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textDark,
                            side: BorderSide(color: context.toliiBorder),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      if (_cafe.instagramHandle?.trim().isNotEmpty ?? false)
                        OutlinedButton.icon(
                          onPressed: () {
                            final handle = _cafe.instagramHandle!.trim();
                            Clipboard.setData(ClipboardData(text: handle));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Copied Instagram $handle'),
                                backgroundColor: AppColors.primary,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          icon: const Icon(Icons.alternate_email_rounded, size: 17),
                          label: Text(_cafe.instagramHandle!.trim()),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textDark,
                            side: BorderSide(color: context.toliiBorder),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Animated Sliding Tab Bar (Matches Discover)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: ToliiSlidingTabs(
                items: const [
                  ToliiTabItem(label: 'Offers'),
                  ToliiTabItem(label: 'Menu'),
                  ToliiTabItem(label: 'About'),
                  ToliiTabItem(label: 'Reviews'),
                ],
                activeIndex: _activeTab,
                onSelected: (i) => setState(() => _activeTab = i),
              ),
            ),
          ),

          // Active Tab Body
          if (_isLoadingDetail &&
              _cafe.menuItems.isEmpty &&
              _cafe.offers.isEmpty &&
              _cafe.reviews.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              sliver: SliverToBoxAdapter(
                child: _buildActiveTabContent(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveTabContent() {
    switch (_activeTab) {
      case 0:
        return _buildOffersTab();
      case 1:
        return _buildMenuTab();
      case 2:
        return _buildAboutTab();
      case 3:
      default:
        return _buildReviewsTab();
    }
  }

  Widget _buildOffersTab() {
    if (_cafe.offers.isEmpty) {
      return _emptySection(
        Icons.local_offer_outlined,
        'No active offers right now',
        'Check back soon for exclusive discounts and vouchers from ${_cafe.name}.',
      );
    }
    return Column(
      children: _cafe.offers
          .map(
            (offer) => CafeOfferCard(
              offer: offer,
              onClaimTap: () => _openOfferCheckout(offer),
            ),
          )
          .toList(),
    );
  }

  Widget _buildMenuTab() {
    if (_cafe.menuItems.isEmpty) {
      return _emptySection(
        Icons.restaurant_menu_rounded,
        'Menu coming soon',
        'The café owner has not published menu items yet.',
      );
    }

    final categories = <String>{
      'All',
      ..._cafe.menuItems.map((m) => m.category.displayLabel),
    }.toList();

    final filtered = _selectedMenuCategory == 'All'
        ? _cafe.menuItems
        : _cafe.menuItems
            .where((m) => m.category.displayLabel == _selectedMenuCategory)
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final cat = categories[i];
              final active = cat == _selectedMenuCategory;
              return GestureDetector(
                onTap: () => setState(() => _selectedMenuCategory = cat),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: active ? AppColors.primary : const Color(0xFFE2E8F0),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    cat,
                    style: AppTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : const Color(0xFF475569),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        ...filtered.map(_menuItemCard),
      ],
    );
  }

  Widget _menuItemCard(CafeMenuItemModel item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.toliiBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 72,
              height: 72,
              child: (item.imageUrl?.trim().isNotEmpty ?? false)
                  ? Image.network(
                      item.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: AppColors.categoryCafeBg,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.coffee_rounded,
                          color: Color(0xFFEA580C),
                        ),
                      ),
                    )
                  : Container(
                      color: AppColors.categoryCafeBg,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.coffee_rounded,
                        color: Color(0xFFEA580C),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: item.isVeg
                              ? const Color(0xFF15803D)
                              : const Color(0xFFDC2626),
                          width: 1.2,
                        ),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: item.isVeg
                              ? const Color(0xFF15803D)
                              : const Color(0xFFDC2626),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (item.isBestseller)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF7ED),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Bestseller',
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFEA580C),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  item.name,
                  style: AppTypography.titleMedium.copyWith(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: context.toliiTextPrimary,
                  ),
                ),
                if (item.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.description.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      fontSize: 12,
                      color: context.toliiTextSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (item.hasToliiDiscount) ...[
                      Text(
                        item.formattedPrice,
                        style: AppTypography.caption.copyWith(
                          fontSize: 12.5,
                          color: const Color(0xFF94A3B8),
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        item.formattedDiscountedPrice!,
                        style: AppTypography.titleMedium.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.offerLabel?.trim().isNotEmpty == true
                              ? item.offerLabel!.trim()
                              : 'Save ${item.formattedSavings}',
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF047857),
                          ),
                        ),
                      ),
                    ] else
                      Text(
                        item.formattedPrice,
                        style: AppTypography.titleMedium.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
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

  Widget _buildAboutTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_cafe.about.trim().isNotEmpty || _cafe.shortDescription.trim().isNotEmpty)
          _infoCard(
            title: 'About',
            child: Text(
              _cafe.about.trim().isNotEmpty
                  ? _cafe.about.trim()
                  : _cafe.shortDescription.trim(),
              style: AppTypography.bodyMedium.copyWith(
                fontSize: 13.5,
                height: 1.5,
                color: context.toliiTextPrimary,
              ),
            ),
          ),
        _infoCard(
          title: 'Address & Hours',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _iconTextRow(Icons.location_on_outlined, _cafe.address),
              if (_cafe.openingHours.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                _iconTextRow(Icons.access_time_rounded, _cafe.openingHours),
              ],
              if (_cafe.phone.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                _iconTextRow(Icons.phone_outlined, _cafe.phone),
              ],
              if (_cafe.email?.trim().isNotEmpty ?? false) ...[
                const SizedBox(height: 10),
                _iconTextRow(Icons.email_outlined, _cafe.email!.trim()),
              ],
              if (_cafe.instagramHandle?.trim().isNotEmpty ?? false) ...[
                const SizedBox(height: 10),
                _iconTextRow(Icons.alternate_email_rounded, _cafe.instagramHandle!.trim()),
              ],
            ],
          ),
        ),
        if (_cafe.facilities.isNotEmpty)
          _infoCard(
            title: 'Facilities',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _cafe.facilities
                  .map(
                    (f) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        f,
                        style: AppTypography.caption.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildReviewsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Customer Reviews (${_cafe.reviews.length})',
              style: AppTypography.titleMedium.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton.icon(
              onPressed: _openWriteReviewSheet,
              icon: const Icon(Icons.rate_review_outlined, size: 17),
              label: const Text('Write Review'),
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_cafe.reviews.isEmpty)
          _emptySection(
            Icons.reviews_outlined,
            'No reviews yet',
            'Be the first to share your experience at ${_cafe.name}.',
          )
        else
          ..._cafe.reviews.map(
            (r) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.toliiSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.toliiBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: AppColors.primarySoft,
                        child: Text(
                          r.userName.isNotEmpty ? r.userName[0].toUpperCase() : 'T',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          r.userName,
                          style: AppTypography.titleMedium.copyWith(fontSize: 14),
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${r.rating}',
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.w700,
                              color: context.toliiTextPrimary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    r.comment,
                    style: AppTypography.bodyMedium.copyWith(
                      fontSize: 13.5,
                      color: context.toliiTextPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _infoCard({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.toliiBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.titleMedium.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _iconTextRow(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: AppTypography.bodyMedium.copyWith(
              fontSize: 13.5,
              color: context.toliiTextPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptySection(IconData icon, String title, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.toliiBorder),
      ),
      child: Column(
        children: [
          Icon(icon, size: 38, color: const Color(0xFF94A3B8)),
          const SizedBox(height: 10),
          Text(
            title,
            style: AppTypography.titleMedium.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
