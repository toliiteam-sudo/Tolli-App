import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../controllers/auth_controller.dart';
import '../../../utils/app_transitions.dart';
import '../controllers/cafes_controller.dart';
import '../models/cafe_models.dart';
import '../widgets/cafe_qr_widget.dart';
import 'my_cafe_coupons_screen.dart';
import '../../../core/theme/tolii_colors.dart';

/// Server-verified offer claim & Razorpay Test Mode checkout screen.
///
/// Security invariants:
/// - Never trusts client-side prices; uses `prepareOfferClaim` response from server.
/// - Never simulates payment success; requires server HMAC-SHA256 verification.
class CafeOfferCheckoutScreen extends StatefulWidget {
  final CafeModel cafe;
  final CafeOfferModel offer;

  const CafeOfferCheckoutScreen({
    super.key,
    required this.cafe,
    required this.offer,
  });

  @override
  State<CafeOfferCheckoutScreen> createState() =>
      _CafeOfferCheckoutScreenState();
}

class _CafeOfferCheckoutScreenState extends State<CafeOfferCheckoutScreen> {
  late final Razorpay _razorpay;
  bool _isProcessing = false;
  bool _isVerifying = false;
  String? _errorMessage;

  String? _pendingCouponId;
  String? _activeOrderId;
  bool _isDebugPreviewCoupon = false;
  CafeCouponModel? _confirmedCoupon;

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  @override
  void dispose() {
    if (_confirmedCoupon == null && _pendingCouponId != null) {
      CafesController.instance.api.cancelPendingCoupon(_pendingCouponId!);
    }
    _razorpay.clear();
    super.dispose();
  }

  Future<void> _handlePaymentSuccess(PaymentSuccessResponse response) async {
    if (!mounted) return;
    final couponId = _pendingCouponId;
    final orderId = response.orderId ?? _activeOrderId;
    final paymentId = response.paymentId;
    final signature = response.signature;

    if (couponId == null ||
        orderId == null ||
        paymentId == null ||
        signature == null ||
        signature.isEmpty) {
      setState(() {
        _isProcessing = false;
        _isVerifying = false;
        _errorMessage =
            'Missing payment signature from Razorpay. No coupon was confirmed.';
      });
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    final verifyRes = await CafesController.instance.api.verifyOfferPayment(
      couponId: couponId,
      razorpayOrderId: orderId,
      razorpayPaymentId: paymentId,
      razorpaySignature: signature,
    );

    if (!mounted) return;
    if (verifyRes.success && verifyRes.coupon != null) {
      _pendingCouponId = null;
      setState(() {
        _isProcessing = false;
        _isVerifying = false;
        _confirmedCoupon = verifyRes.coupon;
      });
      CafesController.instance.loadMyCoupons();
    } else {
      setState(() {
        _isProcessing = false;
        _isVerifying = false;
        _errorMessage = verifyRes.message;
      });
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    final failedCouponId = _pendingCouponId;
    _pendingCouponId = null;
    if (failedCouponId != null) {
      CafesController.instance.api.cancelPendingCoupon(failedCouponId);
    }
    setState(() {
      _isProcessing = false;
      _isVerifying = false;
      _errorMessage =
          (response.message != null && response.message!.trim().isNotEmpty)
              ? response.message!
              : 'Payment was cancelled or failed (Code ${response.code}).';
    });
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    debugPrint('[CafeRazorpay] External wallet: ${response.walletName}');
  }

  Future<void> _startClaimOrPayment() async {
    if (_isProcessing || _isVerifying) return;
    HapticFeedback.mediumImpact();

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    final prep = await CafesController.instance.api.prepareOfferClaim(
      cafeId: widget.cafe.id,
      offerId: widget.offer.id,
    );

    if (!mounted) return;

    if (!prep.success) {
      // Debug-only preview fallback for FREE offers when backend route returns 404.
      // Never used in release builds and never fakes paid Razorpay confirmations.
      if (kDebugMode &&
          widget.offer.isFree &&
          prep.message.toLowerCase().contains('route not found')) {
        final preview = _buildDebugPreviewCoupon();
        CafesController.instance.addDebugPreviewCoupon(preview);
        setState(() {
          _isProcessing = false;
          _isDebugPreviewCoupon = true;
          _confirmedCoupon = preview;
        });
        return;
      }

      setState(() {
        _isProcessing = false;
        _errorMessage = prep.message;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(prep.message),
            backgroundColor: AppColors.errorRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    // Free claim approved authoritatively by server
    if (prep.isFreeClaim) {
      if (prep.coupon != null) {
        setState(() {
          _isProcessing = false;
          _confirmedCoupon = prep.coupon;
        });
        CafesController.instance.loadMyCoupons();
      } else {
        final msg = prep.message.isNotEmpty
            ? prep.message
            : 'Free offer could not be issued because the server did not return a coupon.';
        setState(() {
          _isProcessing = false;
          _errorMessage = msg;
        });
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: AppColors.errorRed,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
      return;
    }

    // Paid offer requires valid server-created Razorpay Test Mode order & key
    final razorpayKey = prep.keyId;
    final orderId = prep.razorpayOrderId;
    final amountPaise = prep.amountPaise;
    final couponId = prep.couponId;

    if (couponId == null ||
        orderId == null ||
        orderId.isEmpty ||
        amountPaise == null ||
        amountPaise <= 0 ||
        razorpayKey == null ||
        razorpayKey.isEmpty ||
        razorpayKey == 'rzp_test_UNCONFIGURED') {
      if (couponId != null) {
        await CafesController.instance.api.cancelPendingCoupon(couponId);
      }
      if (!mounted) return;
      const msg =
          'Razorpay Test Mode payment is not configured on the server yet.';
      setState(() {
        _isProcessing = false;
        _errorMessage = msg;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.errorRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    _pendingCouponId = couponId;
    _activeOrderId = orderId;

    final authState = AuthController.instance.state;
    final rawPhone = authState.phoneNumber.replaceAll(RegExp(r'\D'), '');
    final userPhone = rawPhone.length > 10 && rawPhone.startsWith('91')
        ? rawPhone.substring(2)
        : (rawPhone.isNotEmpty ? rawPhone : '9999999999');

    final options = {
      'key': razorpayKey,
      'amount': amountPaise,
      'name': 'TOLII Cafés',
      'description': '${widget.cafe.name} - ${widget.offer.title}',
      'order_id': orderId,
      'timeout': 300,
      'prefill': {
        'contact': userPhone,
        'email': authState.email.isNotEmpty ? authState.email : 'user@tolii.in',
        'name': authState.displayName.isNotEmpty
            ? authState.displayName
            : 'TOLII User',
      },
      'notes': {
        'mode': 'test',
        'couponId': couponId,
        'cafeId': widget.cafe.id,
        'offerId': widget.offer.id,
      },
      'theme': {
        'color': '#063E9E',
      },
    };

    try {
      _razorpay.open(options);
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    } catch (e) {
      final failedId = _pendingCouponId;
      _pendingCouponId = null;
      if (failedId != null) {
        CafesController.instance.api.cancelPendingCoupon(failedId);
      }
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _errorMessage = 'Could not launch Razorpay checkout: $e';
        });
      }
    }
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
          _confirmedCoupon != null ? 'Your Coupon Pass' : 'Claim Offer',
          style: AppTypography.titleLarge.copyWith(fontSize: 17.5),
        ),
      ),
      body: SafeArea(
        child: _confirmedCoupon != null
            ? _buildConfirmedPass(_confirmedCoupon!)
            : _buildCheckoutReview(),
      ),
    );
  }

  Widget _buildCheckoutReview() {
    final offer = widget.offer;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Offer Summary Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.toliiBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        offer.displayBadge,
                        style: AppTypography.caption.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (!offer.isFree)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'TEST MODE',
                          style: AppTypography.caption.copyWith(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF92400E),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  widget.cafe.name,
                  style: AppTypography.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  offer.title,
                  style: AppTypography.headline.copyWith(fontSize: 19),
                ),
                if (offer.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    offer.description.trim(),
                    style: AppTypography.bodyMedium.copyWith(
                      fontSize: 13.5,
                      color: context.toliiTextSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
                Divider(height: 28, color: context.toliiDivider),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Amount Payable',
                      style: AppTypography.titleMedium.copyWith(fontSize: 15),
                    ),
                    Text(
                      offer.isFree ? 'FREE' : offer.formattedPrice,
                      style: AppTypography.headline.copyWith(
                        fontSize: 20,
                        color: offer.isFree
                            ? const Color(0xFF059669)
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Final price and eligibility are verified securely by the TOLII server before issuing your coupon.',
                  style: AppTypography.caption.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),

          if (offer.termsAndConditions.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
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
                    'Terms & Conditions',
                    style: AppTypography.titleMedium.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    offer.termsAndConditions.trim(),
                    style: AppTypography.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: context.toliiTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: AppColors.errorRed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: AppTypography.caption.copyWith(
                        fontSize: 12.5,
                        color: AppColors.errorRed,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed:
                  (_isProcessing || _isVerifying) ? null : _startClaimOrPayment,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: (_isProcessing || _isVerifying)
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _isVerifying
                              ? 'Verifying payment...'
                              : 'Preparing offer...',
                          style: AppTypography.buttonText,
                        ),
                      ],
                    )
                  : Text(
                      offer.isFree
                          ? 'Claim Free Coupon'
                          : 'Pay ${offer.formattedPrice} with Razorpay',
                      style: AppTypography.buttonText,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  CafeCouponModel _buildDebugPreviewCoupon() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    final code = List.generate(6, (_) => chars[rng.nextInt(chars.length)]).join();
    final now = DateTime.now();
    return CafeCouponModel(
      id: 'debug_preview_${now.millisecondsSinceEpoch}',
      cafeId: widget.cafe.id,
      cafeName: widget.cafe.name,
      offerId: widget.offer.id,
      offerTitle: widget.offer.title,
      redemptionCode: code,
      qrPayload: 'TOLII-DEMO:$code:${widget.offer.id}',
      status: CafeCouponStatus.active,
      amountPaidPaise: 0,
      expiresAt: widget.offer.validUntil ?? now.add(const Duration(days: 7)),
    );
  }

  Widget _buildConfirmedPass(CafeCouponModel coupon) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          if (_isDebugPreviewCoupon) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.science_outlined, size: 18, color: Color(0xFF92400E)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'TEST PREVIEW ONLY — Debug fallback because /api/cafe-offers is not deployed on api.tolii.in yet. Not valid for real redemption.',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: Color(0xFFECFDF5),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              color: Color(0xFF059669),
              size: 32,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Coupon Ready to Redeem!',
            style: AppTypography.headline.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 4),
          Text(
            'Show this code at ${coupon.cafeName} to redeem in person.',
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: context.toliiBorder),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x08000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  coupon.offerTitle,
                  textAlign: TextAlign.center,
                  style: AppTypography.titleLarge.copyWith(fontSize: 17),
                ),
                const SizedBox(height: 4),
                Text(
                  coupon.formattedAmountPaid,
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF059669),
                  ),
                ),
                const SizedBox(height: 20),
                CafeQrWidget(
                  payload: coupon.qrPayload,
                  redemptionCode: coupon.redemptionCode,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).pushReplacement(
                  AppTransitions.slidePageRoute(const MyCafeCouponsScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text('View My Coupons', style: AppTypography.buttonText),
            ),
          ),
        ],
      ),
    );
  }
}
