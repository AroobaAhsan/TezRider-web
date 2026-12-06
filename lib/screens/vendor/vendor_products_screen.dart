import 'package:flutter/material.dart';
import '../../services/user_lookup.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'product_form_screen.dart';
import 'vendor_addons_screen.dart';
import '../../services/category_service.dart';
import '../../utils/store_kind.dart';

const _kPurple = Color(0xFF1B5E20);
const _kBg = Color(0xFFF8F7FF);

class VendorProductsScreen extends StatefulWidget {
  const VendorProductsScreen({super.key});
  @override
  State<VendorProductsScreen> createState() => _VendorProductsScreenState();
}

class _VendorProductsScreenState extends State<VendorProductsScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _products = [];
  bool _loading = true;
  int? _vendorId;
  String? _error;
  List<ShopCategory> _cats = CategoryService.fallback;

  // bulk selection
  bool _selecting = false;
  bool _isFood = false;
  final Set<dynamic> _selected = {};

  @override
  void initState() {
    super.initState();
    CategoryService.load().then((c) {
      if (mounted) setState(() => _cats = c);
    });
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw 'You are not signed in.';
      final rec = await UserLookup.byEmail(user.email!, columns: 'id');
      if (rec == null) throw 'Your account record was not found.';
      _vendorId = rec['id'] as int?;
      // Add-ons are only for food and ice cream stores.
      StoreKind.isFoodVendor(_vendorId).then((food) {
        if (mounted && food != _isFood) setState(() => _isFood = food);
      });

      List data;
      try {
        // soft-deleted items stay in the database (old orders reference them) but are hidden here
        data = await _supabase
            .from('products')
            .select()
            .eq('vendor_id', _vendorId!)
            .or('is_deleted.is.null,is_deleted.eq.false')
            .order('created_at', ascending: false);
      } catch (_) {
        data = await _supabase
            .from('products')
            .select()
            .eq('vendor_id', _vendorId!)
            .order('created_at', ascending: false);
      }
      if (mounted) setState(() => _products = List<Map<String, dynamic>>.from(data));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String title, String msg, {bool error = false}) => Get.snackbar(title, msg,
      backgroundColor: error ? Colors.redAccent : _kPurple,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM);

  Future<void> _toggleAvailability(Map<String, dynamic> p) async {
    final newVal = !(p['is_available'] ?? true);
    try {
      await _supabase.from('products').update({'is_available': newVal}).eq('id', p['id']);
    } catch (e) {
      _toast('Error', 'Could not update stock: $e', error: true);
    }
    _loadProducts();
  }

  /// Soft delete: the row is kept so past orders still show the item.
  Future<void> _softDelete(List<dynamic> ids) async {
    try {
      await _supabase
          .from('products')
          .update({'is_deleted': true, 'is_available': false}).inFilter('id', ids.cast<Object>());
      _toast('Removed', '${ids.length} item(s) removed from your menu.');
    } on PostgrestException catch (e) {
      _toast('Error', 'Could not remove: ${e.message} (run the phase 3 SQL to add is_deleted)', error: true);
    } catch (e) {
      _toast('Error', 'Could not remove: $e', error: true);
    }
    _exitSelection();
    await _loadProducts();
  }

  Future<void> _bulkAvailability(bool available) async {
    try {
      await _supabase
          .from('products')
          .update({'is_available': available}).inFilter('id', _selected.toList().cast<Object>());
      _toast('Updated', '${_selected.length} item(s) marked ${available ? 'in stock' : 'out of stock'}.');
    } catch (e) {
      _toast('Error', 'Could not update: $e', error: true);
    }
    _exitSelection();
    await _loadProducts();
  }

  Future<void> _confirmDelete(List<dynamic> ids, String label) async {
    final ok = await Get.dialog<bool>(AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Remove from menu?', style: TextStyle(fontWeight: FontWeight.w800)),
      content: Text('$label will be hidden from customers. Past orders keep working.'),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
        TextButton(
            onPressed: () => Get.back(result: true),
            child: const Text('Remove', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700))),
      ],
    ));
    if (ok == true) await _softDelete(ids);
  }

  void _exitSelection() {
    if (mounted) {
      setState(() {
        _selecting = false;
        _selected.clear();
      });
    }
  }

  void _openForm({Map<String, dynamic>? existing}) async {
    await Get.to(() => ProductFormScreen(vendorId: _vendorId, existing: existing));
    _loadProducts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kPurple,
        elevation: 0,
        leading: IconButton(
          icon: Icon(_selecting ? Icons.close_rounded : Icons.arrow_back_ios_new, color: Colors.white, size: 20),
          onPressed: _selecting ? _exitSelection : () => Navigator.pop(context),
        ),
        title: Text(_selecting ? '${_selected.length} selected' : 'My Products',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
        actions: _selecting
            ? [
                IconButton(
                    tooltip: 'Mark in stock',
                    icon: const Icon(Icons.check_circle_outline, color: Colors.white),
                    onPressed: _selected.isEmpty ? null : () => _bulkAvailability(true)),
                IconButton(
                    tooltip: 'Mark out of stock',
                    icon: const Icon(Icons.remove_circle_outline, color: Colors.white),
                    onPressed: _selected.isEmpty ? null : () => _bulkAvailability(false)),
                IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                    onPressed: _selected.isEmpty
                        ? null
                        : () => _confirmDelete(_selected.toList(), '${_selected.length} item(s)')),
              ]
            : [
                if (_isFood)
                IconButton(
                    tooltip: 'Add-ons & suggestions',
                    icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.white),
                    onPressed: () => Get.to(() => const VendorAddonsScreen())),
                IconButton(
                    tooltip: 'Select several',
                    icon: const Icon(Icons.checklist_rounded, color: Colors.white),
                    onPressed: () => setState(() => _selecting = true)),
                IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white), onPressed: _loadProducts),
              ],
      ),
      floatingActionButton: _selecting
          ? null
          : FloatingActionButton.extended(
              backgroundColor: _kPurple,
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add_rounded, color: Colors.white),
              label: const Text('Add Product', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _kPurple, strokeWidth: 2))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load products: $_error', textAlign: TextAlign.center)))
              : _products.isEmpty
                  ? Center(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: const [
                      Text('📦', style: TextStyle(fontSize: 64)),
                      SizedBox(height: 16),
                      Text('No products yet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1A1340))),
                      SizedBox(height: 8),
                      Text('Tap + to add your first product.', style: TextStyle(color: Colors.grey, fontSize: 14)),
                    ]))
                  : RefreshIndicator(
                      color: _kPurple,
                      onRefresh: _loadProducts,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                        itemCount: _products.length,
                        itemBuilder: (_, i) => _buildCard(_products[i]),
                      ),
                    ),
    );
  }

  Widget _buildCard(Map<String, dynamic> p) {
    final available = p['is_available'] ?? true;
    final imageUrl = p['image_url'] as String? ?? '';
    final isSel = _selected.contains(p['id']);

    return GestureDetector(
      onLongPress: () => setState(() {
        _selecting = true;
        _selected.add(p['id']);
      }),
      onTap: _selecting
          ? () => setState(() => isSel ? _selected.remove(p['id']) : _selected.add(p['id']))
          : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSel ? _kPurple : Colors.transparent, width: 2),
          boxShadow: [BoxShadow(color: _kPurple.withValues(alpha: 0.07), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Row(children: [
          if (_selecting)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(isSel ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: _kPurple),
            ),
          ClipRRect(
            borderRadius: _selecting ? BorderRadius.zero : const BorderRadius.horizontal(left: Radius.circular(16)),
            child: imageUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: imageUrl,
                    width: 80,
                    height: 80,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => _imgPlaceholder(p['category']),
                    errorWidget: (_, _, _) => _imgPlaceholder(p['category']),
                  )
                : _imgPlaceholder(p['category']),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p['name'] ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF1A1340)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Text('PKR ${p['price']}', style: const TextStyle(color: _kPurple, fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 3),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: _kPurple.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
                    child: Text('${CategoryService.emojiOf(p['category']?.toString(), _cats)} ${p['category'] ?? ''}',
                        style: const TextStyle(color: _kPurple, fontSize: 10, fontWeight: FontWeight.w600)),
                  ),
                  if (!available) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                      child: const Text('Out of stock', style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
          if (!_selecting)
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Switch(
                value: available,
                activeThumbColor: Colors.white,
                activeTrackColor: _kPurple,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (_) => _toggleAvailability(p),
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(Icons.edit_outlined, size: 18, color: _kPurple),
                  onPressed: () => _openForm(existing: p),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                  onPressed: () => _confirmDelete([p['id']], '"${p['name']}"'),
                ),
              ]),
            ]),
          const SizedBox(width: 4),
        ]),
      ),
    );
  }

  Widget _imgPlaceholder(String? cat) {
    return Container(
      width: 80,
      height: 80,
      color: _kPurple.withValues(alpha: 0.07),
      child: Center(child: Text(CategoryService.emojiOf(cat, _cats), style: const TextStyle(fontSize: 28))),
    );
  }
}