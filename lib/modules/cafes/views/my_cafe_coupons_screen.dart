import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../widgets/toli_empty_state.dart';
import '../../../widgets/toli_refresh_indicator.dart';
import '../../../widgets/tolii_sliding_tabs.dart';
import '../controllers/cafes_controller.dart';
import '../models/cafe_models.dart';
import '../widgets/cafe_qr_widget.dart';

class MyCafeCouponsScreen extends StatefulWidget {
  const MyCafeCouponsScreen({super.key});

  @override
  State<MyCafeCouponsScreen> createState() => _MyCafeCouponsScreenState();
}

class _MyCafeCouponsScreenState extends State<MyCafeCouponsScreen> {
  final CafesController _controller = CafesController.instance;
  int _selectedTab = 0; // 0: Active, 1: Redeemed, 2: Expired

  @override
  void initState() {
    super.initState();
    _controller.loadMyCoupons();
  }

  List<CafeCouponModel> _filterCoupons(List<CafeCouponModel> all) {
    switch (_selectedTab) {
      case 0:
        return all
            .where((c) => c.status == CafeCouponStatus.active)
            .toList();
      case 1:
        return all
            .where((c) => c.status == CafeCouponStatus.redeemed)
            .toList();
      case 2:
      default:
        return all
            .where(
              (c) =>
                  c.status == CafeCouponStatus.expired ||
                  c.status == CafeCouponStatus.cancelled ||
                  c.status == CafeCouponStatus.refunded,
            )
            .toList();
    }
  }

  void _showCouponPass(CafeCouponModel coupon) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              coupon.cafeName,
              style: AppTypography.caption.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              coupon.offerTitle,
              textAlign: TextAlign.center,
              style: AppTypography.headline.copyWith(fontSize: 19),
            ),
            const SizedBox(height: 6),
            _statusPill(coupon.status),
            const SizedBox(height: 22),
            CafeQrWidget(
              payload: coupon.qrPayload,
              redemptionCode: coupon.redemptionCode,
            ),
            const SizedBox(height: 16),
            Text(
              coupon.isUsable
                  ? 'Ask café staff to verify and redeem this code at checkout.'
                  : 'This coupon is ${coupon.status.displayLabel.toLowerCase()}.',
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontSize: 12.5),
            ),
          ],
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
          'My TOLII Offers',
          style: AppTypography.titleLarge.copyWith(
            color: context.toliiTextPrimary,
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final filtered = _filterCoupons(_controller.myCoupons);

          return Column(
            children: [
              // Animated Sliding Tab Switcher (Matches Discover)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: ToliiSlidingTabs(
                  items: const [
                    ToliiTabItem(label: 'Active'),
                    ToliiTabItem(label: 'Redeemed'),
                    ToliiTabItem(label: 'Expired'),
                  ],
                  activeIndex: _selectedTab,
                  onSelected: (idx) => setState(() => _selectedTab = idx),
                ),
              ),
              Expanded(
                child: ToliRefreshIndicator(
                  onRefresh: () => _controller.loadMyCoupons(),
                  child: _buildBody(filtered),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBody(List<CafeCouponModel> coupons) {
    if (_controller.isLoadingCoupons && coupons.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_controller.couponsError != null && _controller.myCoupons.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          ToliEmptyState(
            mainIcon: Icons.wifi_off_rounded,
            title: 'Couldn’t load coupons',
            subtitle: _controller.couponsError!,
            primaryCtaText: 'Retry',
            onPrimaryCtaPressed: () => _controller.loadMyCoupons(),
          ),
        ],
      );
    }

    if (coupons.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          ToliEmptyState(
            mainIcon: Icons.confirmation_number_outlined,
            title: _selectedTab == 0
                ? 'No active coupons yet'
                : 'No coupons here',
            subtitle: _selectedTab == 0
                ? 'Explore cafés to claim free discounts and exclusive vouchers.'
                : 'Coupons in this category will appear here.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      itemCount: coupons.length,
      itemBuilder: (context, index) {
        final coupon = coupons[index];
        return GestureDetector(
          onTap: () => _showCouponPass(coupon),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: context.toliiBorder),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x05000000),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: coupon.isUsable
                        ? AppColors.primarySoft
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.qr_code_2_rounded,
                    color: coupon.isUsable
                        ? AppColors.primary
                        : const Color(0xFF94A3B8),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        coupon.cafeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        coupon.offerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.titleMedium.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          _statusPill(coupon.status),
                          const SizedBox(width: 8),
                          Text(
                            coupon.redemptionCode,
                            style: AppTypography.caption.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: context.toliiTextSecondary,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF94A3B8),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _statusPill(CafeCouponStatus status) {
    Color bg;
    Color fg;
    switch (status) {
      case CafeCouponStatus.active:
        bg = const Color(0xFFECFDF5);
        fg = const Color(0xFF047857);
        break;
      case CafeCouponStatus.redeemed:
        bg = AppColors.primarySoft;
        fg = AppColors.primary;
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.displayLabel,
        style: AppTypography.caption.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
