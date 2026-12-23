import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../controllers/cafes_controller.dart';
import '../models/cafe_models.dart';
import '../../../core/theme/tolii_colors.dart';

class CafeOwnerOfferEditorScreen extends StatefulWidget {
  final String cafeId;
  final CafeOfferModel? existingOffer;

  const CafeOwnerOfferEditorScreen({
    super.key,
    required this.cafeId,
    this.existingOffer,
  });

  @override
  State<CafeOwnerOfferEditorScreen> createState() =>
      _CafeOwnerOfferEditorScreenState();
}

class _CafeOwnerOfferEditorScreenState
    extends State<CafeOwnerOfferEditorScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _badgeCtrl = TextEditingController();
  final _priceCtrl = TextEditingController(text: '0');
  final _discountPercentCtrl = TextEditingController(text: '0');
  final _termsCtrl = TextEditingController();

  CafeOfferType _offerType = CafeOfferType.percentOff;
  bool _isActive = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existingOffer;
    if (e != null) {
      _titleCtrl.text = e.title;
      _descCtrl.text = e.description;
      _badgeCtrl.text = e.badgeText;
      _priceCtrl.text = (e.pricePaise / 100.0).toStringAsFixed(0);
      _discountPercentCtrl.text = e.discountPercent.toString();
      _termsCtrl.text = e.termsAndConditions;
      _offerType = e.offerType;
      _isActive = e.isActive;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _badgeCtrl.dispose();
    _priceCtrl.dispose();
    _discountPercentCtrl.dispose();
    _termsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter an offer title.'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }
    final priceRupees = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    final pct = int.tryParse(_discountPercentCtrl.text.trim()) ?? 0;

    setState(() => _saving = true);
    try {
      await CafesController.instance.api.upsertOffer(
        cafeId: widget.cafeId,
        offer: CafeOfferModel(
          id: widget.existingOffer?.id ?? '',
          cafeId: widget.cafeId,
          title: title,
          description: _descCtrl.text.trim(),
          badgeText: _badgeCtrl.text.trim(),
          offerType: _offerType,
          discountPercent: pct.clamp(0, 100),
          pricePaise: (priceRupees * 100).round().clamp(0, 10000000),
          termsAndConditions: _termsCtrl.text.trim(),
          isActive: _isActive,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save offer: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingOffer != null;
    return Scaffold(
      backgroundColor: context.toliiBg,
      appBar: AppBar(
        backgroundColor: context.toliiBgSecondary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          isEdit ? 'Edit Offer' : 'Create Offer',
          style: AppTypography.titleLarge.copyWith(fontSize: 17.5),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field('Offer Title', _titleCtrl),
          _field('Description', _descCtrl, maxLines: 2),
          _field('Badge Text (e.g. 20% OFF)', _badgeCtrl),
          DropdownButtonFormField<CafeOfferType>(
            initialValue: _offerType,
            decoration: InputDecoration(
              labelText: 'Offer Type',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: context.toliiBorder),
              ),
            ),
            items: CafeOfferType.values
                .map(
                  (t) => DropdownMenuItem(
                    value: t,
                    child: Text(t.displayLabel),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _offerType = v);
            },
          ),
          const SizedBox(height: 12),
          _field(
            'Discount % (optional)',
            _discountPercentCtrl,
            keyboardType: TextInputType.number,
          ),
          _field(
            'Voucher Price in ₹ (0 = Free Claim)',
            _priceCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          _field('Terms & Conditions', _termsCtrl, maxLines: 3),
          SwitchListTile(
            title: const Text('Active'),
            value: _isActive,
            activeThumbColor: AppColors.primary,
            onChanged: (v) => setState(() => _isActive = v),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _saving
                  ? const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    )
                  : Text(
                      isEdit ? 'Save Offer' : 'Publish Offer',
                      style: AppTypography.buttonText,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController ctrl, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        maxLines: maxLines,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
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
}
