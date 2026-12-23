import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../controllers/cafes_controller.dart';
import '../models/cafe_models.dart';
import '../../../core/theme/tolii_colors.dart';

class CafeOwnerMenuEditorScreen extends StatefulWidget {
  final String cafeId;
  final CafeMenuItemModel? existingItem;

  const CafeOwnerMenuEditorScreen({
    super.key,
    required this.cafeId,
    this.existingItem,
  });

  @override
  State<CafeOwnerMenuEditorScreen> createState() =>
      _CafeOwnerMenuEditorScreenState();
}

class _CafeOwnerMenuEditorScreenState extends State<CafeOwnerMenuEditorScreen> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _imageCtrl = TextEditingController();
  CafeMenuCategory _category = CafeMenuCategory.coffee;
  bool _isVeg = true;
  bool _isBestseller = false;
  bool _isAvailable = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existingItem;
    if (e != null) {
      _nameCtrl.text = e.name;
      _descCtrl.text = e.description;
      _priceCtrl.text = (e.pricePaise / 100.0).toStringAsFixed(0);
      _imageCtrl.text = e.imageUrl ?? '';
      _category = e.category;
      _isVeg = e.isVeg;
      _isBestseller = e.isBestseller;
      _isAvailable = e.isAvailable;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _imageCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final rupees = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    if (name.isEmpty || rupees <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid name and price.'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await CafesController.instance.api.upsertMenuItem(
        cafeId: widget.cafeId,
        item: CafeMenuItemModel(
          id: widget.existingItem?.id ?? '',
          cafeId: widget.cafeId,
          name: name,
          description: _descCtrl.text.trim(),
          category: _category,
          pricePaise: (rupees * 100).round(),
          imageUrl: _imageCtrl.text.trim().isEmpty ? null : _imageCtrl.text.trim(),
          isVeg: _isVeg,
          isAvailable: _isAvailable,
          isBestseller: _isBestseller,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save menu item: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingItem != null;
    return Scaffold(
      backgroundColor: context.toliiBg,
      appBar: AppBar(
        backgroundColor: context.toliiBgSecondary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          isEdit ? 'Edit Menu Item' : 'Add Menu Item',
          style: AppTypography.titleLarge.copyWith(fontSize: 17.5),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field('Item Name', _nameCtrl),
          _field('Description', _descCtrl, maxLines: 2),
          _field(
            'Price (₹)',
            _priceCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          _field('Photo URL (optional)', _imageCtrl),
          const SizedBox(height: 6),
          DropdownButtonFormField<CafeMenuCategory>(
            initialValue: _category,
            decoration: InputDecoration(
              labelText: 'Category',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: context.toliiBorder),
              ),
            ),
            items: CafeMenuCategory.values
                .map(
                  (c) => DropdownMenuItem(
                    value: c,
                    child: Text(c.displayLabel),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _category = v);
            },
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('Vegetarian'),
            value: _isVeg,
            activeThumbColor: AppColors.primary,
            onChanged: (v) => setState(() => _isVeg = v),
          ),
          SwitchListTile(
            title: const Text('Bestseller'),
            value: _isBestseller,
            activeThumbColor: AppColors.primary,
            onChanged: (v) => setState(() => _isBestseller = v),
          ),
          SwitchListTile(
            title: const Text('Available'),
            value: _isAvailable,
            activeThumbColor: AppColors.primary,
            onChanged: (v) => setState(() => _isAvailable = v),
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
                      isEdit ? 'Save Changes' : 'Add to Menu',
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
