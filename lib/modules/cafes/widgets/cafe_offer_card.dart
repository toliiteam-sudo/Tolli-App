import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../core/theme/tolii_colors.dart';
import '../models/cafe_models.dart';

class CafeOfferCard extends StatelessWidget {
  final CafeOfferModel offer;
  final VoidCallback onClaimTap;

  const CafeOfferCard({
    super.key,
    required this.offer,
    required this.onClaimTap,
  });

  String? _formatExpiry(DateTime? dt) {
    if (dt == null) return null;
    final local = dt.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return 'Valid till ${local.day} ${months[local.month - 1]} ${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final expiry = _formatExpiry(offer.validUntil);
    final disabled = offer.isSoldOut || !offer.isActive;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: disabled
              ? context.toliiBorder
              : context.toliiPrimary.withValues(alpha: 0.28),
          width: 1.2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: disabled ? const Color(0xFFF1F5F9) : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  offer.displayBadge,
                  style: AppTypography.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: disabled ? AppColors.textSecondary : AppColors.primary,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: offer.isFree
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  offer.formattedPrice,
                  style: AppTypography.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: offer.isFree
                        ? const Color(0xFF047857)
                        : const Color(0xFFC2410C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            offer.title,
            style: AppTypography.titleMedium.copyWith(
              fontSize: 15.5,
              color: context.toliiTextPrimary,
            ),
          ),
          if (offer.description.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              offer.description.trim(),
              style: AppTypography.caption.copyWith(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 12),
          // Original price vs TOLII discounted price & savings (McDonald's-style deal row)
          if (offer.formattedOriginalValue != null || offer.formattedSavings != null) ...[
            Row(
              children: [
                if (offer.formattedOriginalValue != null && !offer.isFree) ...[
                  Text(
                    offer.formattedOriginalValue!,
                    style: AppTypography.caption.copyWith(
                      fontSize: 13,
                      color: const Color(0xFF94A3B8),
                      decoration: TextDecoration.lineThrough,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    offer.formattedPrice,
                    style: AppTypography.titleMedium.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (offer.formattedSavings != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      offer.formattedSavings!,
                      style: AppTypography.caption.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF047857),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (offer.minBillPaise > 0)
                      Text(
                        'Min bill ₹${(offer.minBillPaise / 100).round()}',
                        style: AppTypography.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    if (expiry != null)
                      Text(
                        expiry,
                        style: AppTypography.caption.copyWith(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: disabled
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        onClaimTap();
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFCBD5E1),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  offer.isSoldOut
                      ? 'Sold Out'
                      : (offer.isFree ? 'Claim Free' : 'Buy ${offer.formattedPrice}'),
                  style: AppTypography.buttonText.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
