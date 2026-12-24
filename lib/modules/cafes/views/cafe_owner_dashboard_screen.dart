import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../core/network/api_exception.dart';
import '../../../utils/app_transitions.dart';
import '../../../widgets/toli_empty_state.dart';
import '../../../widgets/tolii_sliding_tabs.dart';
import '../controllers/cafes_controller.dart';
import '../models/cafe_models.dart';
import 'cafe_owner_menu_editor_screen.dart';
import 'cafe_owner_offer_editor_screen.dart';
import '../../../core/theme/tolii_colors.dart';

/// Separate, backend-authorized Café Owner & Staff Management Portal.
///
/// Security: Every read/write goes through `/api/cafe-owner/*` requiring
/// a server-verified owner/staff role on the user's JWT.
class CafeOwnerDashboardScreen extends StatefulWidget {
  const CafeOwnerDashboardScreen({super.key});

  @override
  State<CafeOwnerDashboardScreen> createState() =>
      _CafeOwnerDashboardScreenState();
}

class _CafeOwnerDashboardScreenState extends State<CafeOwnerDashboardScreen> {
  final _api = CafesController.instance.api;
  final TextEditingController _codeController = TextEditingController();

  bool _isLoading = true;
  bool _isUnauthorized = false;
  String? _errorMessage;

  List<CafeModel> _ownerCafes = const [];
  CafeModel? _selectedCafe;
  CafeOwnerSummaryModel _summary = const CafeOwnerSummaryModel();
  List<CafeCouponModel> _cafeCoupons = const [];

  int _activeTab = 0; // 0: Overview, 1: Redeem, 2: Menu, 3: Offers

  bool _isCheckingCode = false;
  bool _isRedeeming = false;
  CafeCouponModel? _verifiedCoupon;
  String? _redeemFeedback;
  bool _redeemFeedbackSuccess = false;

  @override
  void initState() {
    super.initState();
    _loadOwnerPortal();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadOwnerPortal() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isUnauthorized = false;
    });
    try {
      final cafes = await _api.fetchOwnerCafes();
      if (!mounted) return;
      if (cafes.isEmpty) {
        setState(() {
          _ownerCafes = const [];
          _selectedCafe = null;
          _isLoading = false;
        });
        return;
      }
      final current = _selectedCafe != null
          ? cafes.firstWhere(
              (c) => c.id == _selectedCafe!.id,
              orElse: () => cafes.first,
            )
          : cafes.first;
      setState(() {
        _ownerCafes = cafes;
        _selectedCafe = current;
      });
      await _loadSelectedCafeData(current.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isUnauthorized = e.statusCode == 401 || e.statusCode == 403;
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to connect to Café Owner Portal.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadSelectedCafeData(String cafeId) async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _api.fetchCafeDetails(cafeId),
        _api.fetchOwnerSummary(cafeId),
        _api.fetchOwnerCoupons(cafeId),
      ]);
      if (!mounted) return;
      final detail = results[0] as CafeModel?;
      setState(() {
        if (detail != null) _selectedCafe = detail;
        _summary = results[1] as CafeOwnerSummaryModel;
        _cafeCoupons = results[2] as List<CafeCouponModel>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Failed to load café details.';
        _isLoading = false;
      });
    }
  }

  Future<void> _verifyCouponCode() async {
    final cafe = _selectedCafe;
    final code = _codeController.text.trim();
    if (cafe == null || code.isEmpty) return;

    setState(() {
      _isCheckingCode = true;
      _verifiedCoupon = null;
      _redeemFeedback = null;
    });

    final res = await _api.lookupCouponForStaff(
      cafeId: cafe.id,
      codeOrQr: code,
    );

    if (!mounted) return;
    setState(() {
      _isCheckingCode = false;
      _verifiedCoupon = res.coupon;
      _redeemFeedback = res.message;
      _redeemFeedbackSuccess = res.success;
    });
  }

  Future<void> _redeemVerifiedCoupon() async {
    final cafe = _selectedCafe;
    final code = _verifiedCoupon?.redemptionCode ?? _codeController.text.trim();
    if (cafe == null || code.isEmpty) return;

    setState(() {
      _isRedeeming = true;
      _redeemFeedback = null;
    });

    final res = await _api.redeemCouponForStaff(
      cafeId: cafe.id,
      codeOrQr: code,
    );

    if (!mounted) return;
    setState(() {
      _isRedeeming = false;
      _redeemFeedback = res.message;
      _redeemFeedbackSuccess = res.success;
      if (res.success) {
        _verifiedCoupon = res.coupon;
        _codeController.clear();
      }
    });

    if (res.success) {
      HapticFeedback.mediumImpact();
      await _loadSelectedCafeData(cafe.id);
    }
  }

  void _openEditCafeSheet(CafeModel cafe) {
    final nameCtrl = TextEditingController(text: cafe.name);
    final shortDescCtrl = TextEditingController(text: cafe.shortDescription);
    final aboutCtrl = TextEditingController(text: cafe.about);
    final addressCtrl = TextEditingController(text: cafe.address);
    final hoursCtrl = TextEditingController(text: cafe.openingHours);
    final phoneCtrl = TextEditingController(text: cafe.phone);
    final coverCtrl = TextEditingController(text: cafe.coverImageUrl);
    final facilitiesCtrl = TextEditingController(text: cafe.facilities.join(', '));
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            maxChildSize: 0.95,
            minChildSize: 0.5,
            builder: (ctx, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              children: [
                Text(
                  'Edit Café Details',
                  style: AppTypography.titleLarge.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 16),
                _sheetField('Café Name', nameCtrl),
                _sheetField('Short Description', shortDescCtrl, maxLines: 2),
                _sheetField('About', aboutCtrl, maxLines: 3),
                _sheetField('Address', addressCtrl, maxLines: 2),
                _sheetField('Opening Hours', hoursCtrl),
                _sheetField('Contact Phone', phoneCtrl),
                _sheetField('Cover Photo URL', coverCtrl),
                _sheetField('Facilities (comma-separated)', facilitiesCtrl),
                const SizedBox(height: 14),
                SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            setSheetState(() => saving = true);
                            final updated = CafeModel(
                              id: cafe.id,
                              ownerUserId: cafe.ownerUserId,
                              name: nameCtrl.text.trim(),
                              category: cafe.category,
                              shortDescription: shortDescCtrl.text.trim(),
                              about: aboutCtrl.text.trim(),
                              city: cafe.city,
                              area: cafe.area,
                              address: addressCtrl.text.trim(),
                              latitude: cafe.latitude,
                              longitude: cafe.longitude,
                              openingHours: hoursCtrl.text.trim(),
                              phone: phoneCtrl.text.trim(),
                              email: cafe.email,
                              instagramHandle: cafe.instagramHandle,
                              website: cafe.website,
                              coverImageUrl: coverCtrl.text.trim(),
                              galleryUrls: cafe.galleryUrls,
                              facilities: facilitiesCtrl.text
                                  .split(',')
                                  .map((e) => e.trim())
                                  .where((e) => e.isNotEmpty)
                                  .toList(),
                              averageCostForTwoRupees: cafe.averageCostForTwoRupees,
                            );
                            try {
                              await _api.updateOwnerCafe(updated);
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              await _loadSelectedCafeData(cafe.id);
                            } catch (e) {
                              setSheetState(() => saving = false);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Save failed: $e'),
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
                    child: saving
                        ? const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          )
                        : Text('Save Changes', style: AppTypography.buttonText),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sheetField(String label, TextEditingController ctrl, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: AppColors.background,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: context.toliiBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: context.toliiBorder),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.toliiBg,
      appBar: AppBar(
        backgroundColor: context.toliiBgSecondary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: context.toliiTextPrimary),
        title: Text(
          'Café Owner Portal',
          style: AppTypography.titleLarge.copyWith(fontSize: 18),
        ),
        actions: [
          IconButton(
            onPressed: _loadOwnerPortal,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildContent(),
    );
  }

  Widget _buildContent() {
    if (_isLoading && _selectedCafe == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_isUnauthorized) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: ToliEmptyState(
          mainIcon: Icons.lock_outline_rounded,
          title: 'Owner Access Required',
          subtitle:
              'This portal is restricted to authorized café owners and staff. Contact TOLII support to onboard your café.',
        ),
      );
    }

    if (_errorMessage != null && _selectedCafe == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: ToliEmptyState(
          mainIcon: Icons.error_outline_rounded,
          title: 'Unable to open portal',
          subtitle: _errorMessage!,
          primaryCtaText: 'Retry',
          onPrimaryCtaPressed: _loadOwnerPortal,
        ),
      );
    }

    final cafe = _selectedCafe;
    if (cafe == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: ToliEmptyState(
          mainIcon: Icons.storefront_outlined,
          title: 'No cafés assigned yet',
          subtitle:
              'No café listings are linked to this account. Reach out to the TOLII team to register your café.',
        ),
      );
    }

    return Column(
      children: [
        // Café Selector Header
        Container(
          color: context.toliiSurface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: _ownerCafes.length > 1
                    ? DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: cafe.id,
                          isExpanded: true,
                          items: _ownerCafes
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text(
                                    c.name,
                                    style: AppTypography.titleMedium,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (id) {
                            if (id != null) _loadSelectedCafeData(id);
                          },
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cafe.name,
                            style: AppTypography.titleLarge.copyWith(fontSize: 17),
                          ),
                          Text(
                            cafe.displayLocation,
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
              ),
              OutlinedButton.icon(
                onPressed: () => _openEditCafeSheet(cafe),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.3),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Animated Sliding Tabs (Matches Discover)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: ToliiSlidingTabs(
            items: const [
              ToliiTabItem(label: 'Overview'),
              ToliiTabItem(label: 'Redeem'),
              ToliiTabItem(label: 'Menu'),
              ToliiTabItem(label: 'Offers'),
            ],
            activeIndex: _activeTab,
            onSelected: (idx) => setState(() => _activeTab = idx),
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
            child: _buildTabBody(cafe),
          ),
        ),
      ],
    );
  }

  Widget _buildTabBody(CafeModel cafe) {
    switch (_activeTab) {
      case 0:
        return _buildOverviewTab();
      case 1:
        return _buildRedeemTab();
      case 2:
        return _buildMenuTab(cafe);
      case 3:
      default:
        return _buildOffersTab(cafe);
    }
  }

  Widget _buildOverviewTab() {
    return Column(
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.45,
          children: [
            _statCard(
              'Active Offers',
              '${_summary.totalActiveOffers}',
              Icons.local_offer_outlined,
            ),
            _statCard(
              'Coupons Issued',
              '${_summary.totalCouponsIssued}',
              Icons.confirmation_number_outlined,
            ),
            _statCard(
              'Redeemed',
              '${_summary.totalCouponsRedeemed}',
              Icons.verified_outlined,
            ),
            _statCard(
              'Revenue',
              '₹${(_summary.totalRevenuePaise / 100).round()}',
              Icons.payments_outlined,
            ),
          ],
        ),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.toliiBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, size: 22, color: AppColors.primary),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: AppTypography.headline.copyWith(fontSize: 20),
              ),
              Text(label, style: AppTypography.caption),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRedeemTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.toliiSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.toliiBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Verify & Redeem Coupon',
                style: AppTypography.titleMedium.copyWith(fontSize: 15.5),
              ),
              const SizedBox(height: 6),
              Text(
                'Enter the customer’s redemption code to verify validity before redeeming.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _codeController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        hintText: 'e.g. TOL-8F2K-91XQ',
                        filled: true,
                        fillColor: AppColors.background,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.toliiBorder),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isCheckingCode ? null : _verifyCouponCode,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isCheckingCode
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Verify'),
                    ),
                  ),
                ],
              ),
              if (_redeemFeedback != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _redeemFeedbackSuccess
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _redeemFeedback!,
                    style: AppTypography.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: _redeemFeedbackSuccess
                          ? const Color(0xFF047857)
                          : AppColors.errorRed,
                    ),
                  ),
                ),
              ],
              if (_verifiedCoupon != null && _verifiedCoupon!.isUsable) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _isRedeeming ? null : _redeemVerifiedCoupon,
                    icon: const Icon(Icons.verified_rounded, size: 18),
                    label: Text(
                      _isRedeeming
                          ? 'Redeeming...'
                          : 'Confirm & Redeem ${_verifiedCoupon!.offerTitle}',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Issued Coupons (${_cafeCoupons.length})',
          style: AppTypography.titleMedium.copyWith(fontSize: 15),
        ),
        const SizedBox(height: 10),
        ..._cafeCoupons.map(
          (c) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.toliiBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.offerTitle, style: AppTypography.titleMedium.copyWith(fontSize: 14)),
                      const SizedBox(height: 2),
                      Text(
                        '${c.redemptionCode} • ${c.userName ?? 'Customer'}',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                Text(
                  c.status.displayLabel,
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: c.isUsable ? const Color(0xFF059669) : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMenuTab(CafeModel cafe) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            onPressed: () async {
              final changed = await Navigator.of(context).push<bool>(
                AppTransitions.slidePageRoute(
                  CafeOwnerMenuEditorScreen(cafeId: cafe.id),
                ),
              );
              if (changed == true) _loadSelectedCafeData(cafe.id);
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Menu Item'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(height: 14),
        ...cafe.menuItems.map(
          (item) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.toliiBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: AppTypography.titleMedium.copyWith(fontSize: 14.5)),
                      Text(
                        '${item.category.displayLabel} • ${item.formattedPrice}',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.primary),
                  onPressed: () async {
                    final changed = await Navigator.of(context).push<bool>(
                      AppTransitions.slidePageRoute(
                        CafeOwnerMenuEditorScreen(
                          cafeId: cafe.id,
                          existingItem: item,
                        ),
                      ),
                    );
                    if (changed == true) _loadSelectedCafeData(cafe.id);
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.errorRed),
                  onPressed: () async {
                    await _api.deleteMenuItem(cafeId: cafe.id, itemId: item.id);
                    _loadSelectedCafeData(cafe.id);
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOffersTab(CafeModel cafe) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            onPressed: () async {
              final changed = await Navigator.of(context).push<bool>(
                AppTransitions.slidePageRoute(
                  CafeOwnerOfferEditorScreen(cafeId: cafe.id),
                ),
              );
              if (changed == true) _loadSelectedCafeData(cafe.id);
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create Offer'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(height: 14),
        ...cafe.offers.map(
          (offer) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.toliiBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(offer.title, style: AppTypography.titleMedium.copyWith(fontSize: 14.5)),
                      Text(
                        '${offer.displayBadge} • ${offer.formattedPrice} • ${offer.isActive ? 'Active' : 'Paused'}',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.primary),
                  onPressed: () async {
                    final changed = await Navigator.of(context).push<bool>(
                      AppTransitions.slidePageRoute(
                        CafeOwnerOfferEditorScreen(
                          cafeId: cafe.id,
                          existingOffer: offer,
                        ),
                      ),
                    );
                    if (changed == true) _loadSelectedCafeData(cafe.id);
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.errorRed),
                  onPressed: () async {
                    await _api.deleteOffer(cafeId: cafe.id, offerId: offer.id);
                    _loadSelectedCafeData(cafe.id);
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
