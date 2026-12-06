import '../../services/category_service.dart';
import '../../services/user_lookup.dart';
import '../../utils/otc_items.dart';
import '../../utils/product_variants.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

const _kPurple  = Color(0xFF1B5E20);
const _kBg      = Color(0xFFF8F7FF);
const _kTextSub = Color(0xFF6B6B8A);

class ProductFormScreen extends StatefulWidget {
  final int? vendorId;
  final Map<String, dynamic>? existing;

  const ProductFormScreen({super.key, required this.vendorId, this.existing});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _supabase   = Supabase.instance.client;
  final _nameCtrl   = TextEditingController();
  final _descCtrl   = TextEditingController();
  final _priceCtrl  = TextEditingController();
  final _imageCtrl  = TextEditingController();

  String _category   = 'Food';
  bool   _available  = true;
  bool   _saving     = false;
  XFile? _selectedImage;

  /// Sizes / colours the customer picks from (clothing; same as the app).
  final List<String> _sizes = [];
  final List<String> _colors = [];
  final _customSizeCtrl = TextEditingController();
  final _customColorCtrl = TextEditingController();
  bool get _isClothingCategory => ProductVariants.isClothingCategory(_category);

  bool get _isMedicineCategory {
    final c = _category.toLowerCase();
    return c.contains('pharma') || c.contains('medic');
  }

  /// Vendor's own choice; until they touch the switch it follows the name
  /// (masks, bandages ... need no prescription, medicines do).
  bool? _rxChoice;
  bool get _requiresRx => _rxChoice ?? !OtcItems.isOverTheCounter(_nameCtrl.text);

  bool get _isEditing => widget.existing != null;

 List<Map<String, dynamic>> _dbCategories = [];

  @override
  void initState() {
    super.initState();
    _loadCategories();

    if (_isEditing) {
      final p = widget.existing!;
      _nameCtrl.text  = p['name']        ?? '';
      _descCtrl.text  = p['description'] ?? '';
      _priceCtrl.text = p['price']?.toString() ?? '';
      _imageCtrl.text = p['image_url']   ?? '';
      _category = p['category'] ?? 'Food';
      _available = p['is_available'] ?? true;
      _sizes.addAll(ProductVariants.stringList(p['sizes']));
      _colors.addAll(ProductVariants.stringList(p['colors']));
      if (p['requires_prescription'] is bool) _rxChoice = p['requires_prescription'] as bool;
    }
    // Refresh the prescription hint while the vendor types the name.
    _nameCtrl.addListener(() {
      if (_rxChoice == null && _isMedicineCategory && mounted) setState(() {});
    });
  }

Future<void> _loadCategories() async {
  final cats = await CategoryService.load(refresh: true);
  if (!mounted) return;
  final list = cats
      .map((c) => <String, dynamic>{'name': c.name, 'image_url': c.imageUrl, 'icon': c.icon})
      .toList();
  final existing = _isEditing ? widget.existing!['category']?.toString() : null;
  // keep a product's current category selectable even if it is no longer in the table
  if (existing != null && existing.isNotEmpty && !list.any((c) => c['name'] == existing)) {
    list.add(<String, dynamic>{'name': existing, 'image_url': null, 'icon': CategoryService.emojiOf(existing)});
  }
  setState(() {
    _dbCategories = list;
    if (_isEditing) {
      _category = existing ?? _category;
    } else if (!list.any((c) => c['name'] == _category) && list.isNotEmpty) {
      _category = list.first['name'] as String;
    }
  });
}

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _imageCtrl.dispose();
    _customSizeCtrl.dispose();
    _customColorCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
  final picker = ImagePicker();

  final image = await picker.pickImage(
    source: ImageSource.gallery,
    // Phone: resize big gallery photos. Chrome: keep the original file
    // (the picker's web resizer produced "scaled_" files that failed to decode).
    maxWidth: kIsWeb ? null : 1000,
    maxHeight: kIsWeb ? null : 1000,
    imageQuality: kIsWeb ? null : 80,
  );

  if (image != null) {
    setState(() {
      _selectedImage = image;
    });
  }
}

 Future<void> _save() async {
  try {
    final session = _supabase.auth.currentSession;
    if (session == null) {
      Get.snackbar('Error', 'Session expired, please login again');
      Get.offAllNamed('/login'); // apna login route lagayein
      return;
    }
    if (session.isExpired) {
      await _supabase.auth.refreshSession();
    }
    } catch (e) {
    debugPrint("🔥 Session refresh failed: $e");
    Get.snackbar('Error', 'Session expired, please login again');
    Get.offAllNamed('/login');
    return;
  }
  
  final name = _nameCtrl.text.trim();
  final price = double.tryParse(_priceCtrl.text.trim());

  if (name.isEmpty || price == null) {
    Get.snackbar(
      'Error',
      'Name and a valid price are required.',
      backgroundColor: Colors.redAccent,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      borderRadius: 14,
    );
    return;
  }

  setState(() => _saving = true);

  try {
    // Current logged-in user
    final user = _supabase.auth.currentUser;

    debugPrint("USER = ${user?.email}");
    debugPrint("AUTH UID = ${user?.id}");
    debugPrint("SESSION = ${_supabase.auth.currentSession != null}");

    if (user == null) {
      throw Exception('User is not logged in');
    }

    final session = _supabase.auth.currentSession;
    debugPrint("AUTH UID = ${session?.user.id}");
    debugPrint("AUTH EMAIL = ${session?.user.email}");

    debugPrint("Current User = ${user.email}");

    // Get vendor ID from users table
    final userRecord = await UserLookup.byEmail(user.email!, columns: 'id, email, role');

    debugPrint("User Record = $userRecord");

    if (userRecord == null) {
      throw Exception('Vendor record not found in users table');
    }

    if (userRecord['role'] != 'vendor') {
      throw Exception('Current user is not a vendor');
    }

    final vendorId = userRecord['id'];

    debugPrint("Vendor ID = $vendorId");
    // 🔍 RLS function test
    final vendorCheck = await _supabase.rpc(
     'is_current_vendor',
      params: {
       'p_vendor_id': vendorId,
    },
);

    debugPrint("🔥 is_current_vendor($vendorId) = $vendorCheck");
    debugPrint("🔥 vendorCheck type = ${vendorCheck.runtimeType}");
    debugPrint("Category = $_category");
    debugPrint("Product Name = $name");

    // Keep the current photo when editing without choosing a new one.
    String imageUrl = _imageCtrl.text.trim();

if (_selectedImage != null) {
  final bytes = await _selectedImage!.readAsBytes();

  // safe filename: no spaces/brackets, correct extension
  final rawName = _selectedImage!.name;
  final ext = rawName.contains('.')
      ? rawName.split('.').last.toLowerCase()
      : 'jpg';
  final mime = _selectedImage!.mimeType ??
      (ext == 'png'
          ? 'image/png'
          : ext == 'webp'
              ? 'image/webp'
              : 'image/jpeg');

  final filePath =
      'products/${DateTime.now().millisecondsSinceEpoch}.$ext';

  await _supabase.storage
      .from('product-images')
      .uploadBinary(
        filePath,
        bytes,
        fileOptions: FileOptions(
          upsert: true,
          contentType: mime,
        ),
      );

  imageUrl = _supabase.storage
      .from('product-images')
      .getPublicUrl(filePath);

  debugPrint("🔥 IMAGE URL = $imageUrl");
}

    final data = {
      'vendor_id': vendorId,
      'name': name,
      'description': _descCtrl.text.trim(),
      'price': price,
      'image_url': imageUrl,
      'category': _category,
      'is_available': _available,
      'requires_prescription': _isMedicineCategory && _requiresRx,
      'sizes': _isClothingCategory ? _sizes : <String>[],
      'colors': _isClothingCategory ? _colors : <String>[],
    };

    debugPrint("Data = $data");
   

if (vendorCheck != true) {
  throw Exception(
    'Vendor verification failed. vendor_id=$vendorId, result=$vendorCheck',
  );
}

    Future<void> write(Map<String, dynamic> row) async {
      if (_isEditing) {
        await _supabase.from('products').update(row).eq('id', widget.existing!['id']);
      } else {
        await _supabase.from('products').insert(row).select();
      }
    }

    try {
      await write(data);
    } on PostgrestException catch (e) {
      // Sizes / colours columns not added yet: save the rest and say so.
      final missingColumn = e.code == '42703' || e.code == 'PGRST204';
      if (!missingColumn) rethrow;
      await write(Map<String, dynamic>.from(data)..remove('sizes')..remove('colors'));
      if (_isClothingCategory && (_sizes.isNotEmpty || _colors.isNotEmpty)) {
        Get.snackbar('Sizes not saved',
            'The product was saved, but sizes and colours need a database update (product_sizes_colors_migration.sql).',
            snackPosition: SnackPosition.BOTTOM, duration: const Duration(seconds: 5));
      }
    }
    debugPrint("🔥 BEFORE GET BACK");


    Get.back();

    Get.snackbar(
      _isEditing ? 'Updated ✅' : 'Added ✅',
      'Product saved successfully.',
      backgroundColor: _kPurple,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      borderRadius: 14,
      duration: const Duration(seconds: 2),
    );

  } catch (e) {
    debugPrint("SAVE ERROR = $e");

    Get.snackbar(
      'Error',
      'Failed to save: $e',
      backgroundColor: Colors.redAccent,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
    );

  } finally {
    if (mounted) {
      setState(() => _saving = false);
    }
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kPurple,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(_isEditing ? 'Edit Product' : 'Add Product',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Save',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          if (_imageCtrl.text.isNotEmpty)
            Container(
              height: 160,
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
              clipBehavior: Clip.antiAlias,
              child: Image.network(_imageCtrl.text, fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink()),
            ),

          _card(children: [
            _field(_nameCtrl,  'Product Name',  Icons.shopping_bag_outlined,  TextInputType.text),
            const SizedBox(height: 14),
            _field(_descCtrl,  'Description (optional)', Icons.notes_rounded, TextInputType.multiline,
                maxLines: 3),
            const SizedBox(height: 14),
            _field(_priceCtrl, 'Price (PKR)',   Icons.monetization_on_outlined, TextInputType.number),
            const SizedBox(height: 14),
           const SizedBox(height: 12),

OutlinedButton.icon(
  onPressed: _pickImage,
  icon: const Icon(Icons.photo_library_outlined),
  label: Text(
    _selectedImage == null
        ? 'Choose Product Image'
        : 'Change Product Image',
  ),
),
          ]),

          const SizedBox(height: 16),

          _card(children: [
            const Text('Category',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF1A1340))),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8,
              children: _dbCategories.map((cat) {
                final name = cat['name'];
                final sel = _category == name;

                return GestureDetector(
                  onTap: () => setState(() {
                    _category = name;
                    // New clothing product: start with the common sizes
                    // ticked so customers always get a choice.
                    if (!_isEditing && ProductVariants.isClothingCategory(name) && _sizes.isEmpty) {
                      _sizes.addAll(['S', 'M', 'L', 'XL']);
                    }
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: sel ? _kPurple : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: sel ? _kPurple : _kPurple.withValues(alpha: 0.20)),
                      boxShadow: sel
                          ? [BoxShadow(color: _kPurple.withValues(alpha: 0.25),
                                blurRadius: 8, offset: const Offset(0, 3))]
                          : [],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      CategoryService.avatar(
                          ShopCategory(name, imageUrl: cat['image_url'] as String?, icon: (cat['icon'] ?? '🛍️').toString()),
                          size: 22),
                      const SizedBox(width: 8),
                      Text(name,
                          style: TextStyle(
                            color: sel ? Colors.white : _kTextSub,
                            fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                            fontSize: 13,
                          )),
                    ]),
                  ),
                );
              }).toList(),
            ),
          ]),

          if (_isClothingCategory) ...[
            const SizedBox(height: 16),
            _buildVariantsCard(),
          ],

          if (_isMedicineCategory) ...[
            const SizedBox(height: 16),
            _card(children: [
              Row(children: [
                const Icon(Icons.medical_information_rounded, color: _kPurple),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Prescription required',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF1A1340))),
                  const SizedBox(height: 2),
                  Text(_requiresRx
                          ? 'Customers must attach a prescription. You verify it before you can accept the order.'
                          : 'No prescription needed (masks, bandages, sanitizer and other everyday items).',
                      style: const TextStyle(color: _kTextSub, fontSize: 12)),
                ])),
                Switch(
                  value: _requiresRx,
                  activeThumbColor: Colors.white,
                  activeTrackColor: _kPurple,
                  onChanged: (v) => setState(() => _rxChoice = v),
                ),
              ]),
              const SizedBox(height: 6),
              const Text('Keep it ON for medicines (tablets, syrups, injections). Turn it OFF only for everyday items.',
                  style: TextStyle(color: _kTextSub, fontSize: 11.5)),
            ]),
          ],

          const SizedBox(height: 16),

          _card(children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Available for order',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF1A1340))),
                const SizedBox(height: 2),
                Text(_available ? 'Visible to customers' : 'Hidden from store',
                    style: const TextStyle(color: _kTextSub, fontSize: 12)),
              ])),
              Switch(
                value: _available,
                activeThumbColor: Colors.white,
                activeTrackColor: _kPurple,
                onChanged: (v) => setState(() => _available = v),
              ),
            ]),
          ]),

          const SizedBox(height: 28),

          SizedBox(
            width: double.infinity, height: 54,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: _saving
                  ? const CircularProgressIndicator(color: Colors.white, strokeWidth: 2)
                  : Text(_isEditing ? 'Save Changes' : 'Add Product',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),

          const SizedBox(height: 20),
        ]),
      ),
    );
  }

  void _toggle(List<String> list, String value) {
    setState(() {
      final i = list.indexWhere((e) => e.toLowerCase() == value.toLowerCase());
      i >= 0 ? list.removeAt(i) : list.add(value);
    });
  }

  void _addCustom(List<String> list, TextEditingController ctrl) {
    final v = ctrl.text.trim();
    if (v.isEmpty) return;
    if (!list.any((e) => e.toLowerCase() == v.toLowerCase())) setState(() => list.add(v));
    ctrl.clear();
  }

  Widget _buildVariantsCard() {
    const titleStyle = TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF1A1340));
    final customSizes = _sizes
        .where((s) => !ProductVariants.presetSizes.any((p) => p.toLowerCase() == s.toLowerCase()))
        .toList();
    final customColors = _colors.where((c) => ProductVariants.swatchOf(c) == null).toList();

    Widget chip(String label, bool sel, VoidCallback onTap, {Color? swatch}) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: sel ? _kPurple : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: sel ? _kPurple : _kPurple.withValues(alpha: 0.20)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (swatch != null) ...[
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black26),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(label,
                style: TextStyle(
                  color: sel ? Colors.white : _kTextSub,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13,
                )),
          ]),
        ),
      );
    }

    Widget customRow(TextEditingController ctrl, String hint, VoidCallback onAdd) {
      return Row(children: [
        Expanded(
          child: TextField(
            controller: ctrl,
            onSubmitted: (_) => onAdd(),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              filled: true,
              fillColor: _kBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          onPressed: onAdd,
          style: IconButton.styleFrom(backgroundColor: _kPurple),
          icon: const Icon(Icons.add, color: Colors.white, size: 18),
        ),
      ]);
    }

    return _card(children: [
      const Text('Sizes & Colours', style: titleStyle),
      const SizedBox(height: 2),
      const Text('Customers pick one size and colour before adding to cart. Leave empty if not needed.',
          style: TextStyle(color: _kTextSub, fontSize: 12)),
      const SizedBox(height: 14),
      Text('Available sizes', style: titleStyle.copyWith(fontSize: 13)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in ProductVariants.presetSizes)
          chip(s, _sizes.any((e) => e.toLowerCase() == s.toLowerCase()), () => _toggle(_sizes, s)),
        for (final s in customSizes) chip('$s ✕', true, () => _toggle(_sizes, s)),
      ]),
      const SizedBox(height: 8),
      customRow(_customSizeCtrl, 'Other size (e.g. 38, 40, 7-8 yrs)', () => _addCustom(_sizes, _customSizeCtrl)),
      const SizedBox(height: 18),
      Text('Available colours', style: titleStyle.copyWith(fontSize: 13)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in ProductVariants.presetColors.entries)
          chip(e.key, _colors.any((c) => c.toLowerCase() == e.key.toLowerCase()), () => _toggle(_colors, e.key),
              swatch: e.value),
        for (final c in customColors) chip('$c ✕', true, () => _toggle(_colors, c)),
      ]),
      const SizedBox(height: 8),
      customRow(_customColorCtrl, 'Other colour (e.g. Mustard)', () => _addCustom(_colors, _customColorCtrl)),
    ]);
  }

  Widget _card({required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: _kPurple.withValues(alpha: 0.07), blurRadius: 14, offset: const Offset(0, 5)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label,
    IconData icon,
    TextInputType type, {
    int maxLines = 1,
    void Function(String)? onChanged,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      maxLines: maxLines,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _kPurple, size: 20),
        filled: true,
        fillColor: _kBg,
        labelStyle: const TextStyle(color: _kTextSub),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: _kPurple.withValues(alpha: 0.15)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kPurple, width: 1.5),
        ),
      ),
    );
  }
}