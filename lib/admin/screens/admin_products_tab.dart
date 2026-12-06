import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../controllers/admin_ops_controller.dart';
import '../widgets/admin_common.dart';

/// Admin view of every product, with the vendor and store it belongs to.
/// products.vendor_id = users.id of the vendor; store details come from the
/// `vendors` table (matched on user_id).
class AdminProductsTab extends StatefulWidget {
  const AdminProductsTab({super.key});
  @override
  State<AdminProductsTab> createState() => _AdminProductsTabState();
}

class _AdminProductsTabState extends State<AdminProductsTab> {
  final ops = Get.find<AdminOpsController>();
  String _filter = 'all';
  String _q = '';
  // products whose picture failed to load (mock / broken rows) -> hidden
  final Set<String> _broken = {};

  String _s(dynamic v) => v?.toString().trim() ?? '';

  /// Everything the admin wants to know about the vendor behind a product.
  _VendorInfo _vendor(Map<String, dynamic> p) {
    final vid = _s(p['vendor_id']);
    final user = ops.userById(vid);
    final store = ops.stores[vid] ?? const <String, dynamic>{};
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = _s(store[k]);
        if (v.isNotEmpty) return v;
      }
      return '';
    }

    return _VendorInfo(
      id: vid,
      vendorName: user?.name ?? 'Vendor $vid',
      email: user?.email ?? '',
      storeName: pick(['store_name']).isNotEmpty
          ? pick(['store_name'])
          : (user?.storeName ?? ''),
      storeDescription: pick(['description', 'store_description', 'about', 'bio']),
      storeAddress: pick(['address']),
    );
  }

  /// Only real products uploaded by vendors to Supabase Storage (hide mock/seed rows).
  bool _hasImage(Map<String, dynamic> p) =>
      isVendorUploadedProduct(p) && _imgUrl(p['image_url']).isNotEmpty;

  /// Cleans the stored value: takes the first link if several are stored,
  /// trims quotes/brackets/spaces and encodes unsafe characters.
  String _imgUrl(dynamic raw) {
    var u = _s(raw).replaceAll(RegExp(r'''[\[\]"']'''), '');
    if (u.contains(',')) u = u.split(',').first.trim();
    if (!u.toLowerCase().startsWith('http')) return '';
    try {
      return Uri.encodeFull(Uri.decodeFull(u));
    } catch (_) {
      return u;
    }
  }

  bool _match(Map<String, dynamic> p) {
    if (!_hasImage(p) || _broken.contains(_s(p['id']))) return false;
    final avail = p['is_available'] != false;
    if (_filter == 'available' && !avail) return false;
    if (_filter == 'unavailable' && avail) return false;
    if (_q.isEmpty) return true;
    final v = _vendor(p);
    final hay = [
      _s(p['name']), _s(p['category']), _s(p['description']),
      v.vendorName, v.storeName, v.storeDescription,
    ].join(' ').toLowerCase();
    return hay.contains(_q);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Obx(() {
            final count = ops.products.where((p) => _hasImage(p) && !_broken.contains(_s(p['id']))).length;
            return PortalSectionHeader(
              title: 'Products Catalog',
              subtitle: '$count active catalog items across partner stores',
              icon: Icons.inventory_2_rounded,
              color: AppColors.primaryLight,
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: const InputDecoration(
                hintText: 'Search product, vendor, store or category',
                prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: adminFilterChips<String>(
            values: const ['all', 'available', 'unavailable'], selected: _filter,
            label: (v) => v[0].toUpperCase() + v.substring(1),
            onTap: (v) => setState(() => _filter = v),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(child: Obx(() {
          // touch both observables so the list rebuilds when either changes
          ops.stores.length;
          ops.allUsers.length;
          final list = ops.products.where(_match).toList();
          if (list.isEmpty) {
            return Center(child: Text(ops.error.value ?? 'No products found.',
                style: const TextStyle(color: AppColors.textSecondary)));
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            itemCount: list.length,
            itemBuilder: (_, i) => _card(list[i]),
          );
        })),
      ]),
    );
  }

  Widget _thumb(String url, {double size = 64, VoidCallback? onFail}) {
    final ph = Container(
      width: size, height: size,
      decoration: BoxDecoration(color: AppColors.bgLight, borderRadius: BorderRadius.circular(12)),
      child: const Icon(Icons.image_not_supported_outlined, color: AppColors.textHint, size: 22),
    );
    if (url.isEmpty) return ph;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        width: size, height: size, fit: BoxFit.cover,
        // decode small thumbnails only -> faster than full-size images
        cacheWidth: (size * 3).round(),
        // <img> tag fallback: shows images even when the host has no CORS headers
        webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
        loadingBuilder: (_, child, prog) => prog == null ? child : ph,
        errorBuilder: (_, _, _) {
          if (onFail != null) WidgetsBinding.instance.addPostFrameCallback((_) => onFail());
          return ph;
        },
      ),
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final v = _vendor(p);
    final avail = p['is_available'] != false;
    final price = p['price'] is num ? (p['price'] as num).toStringAsFixed(0) : _s(p['price']);
    return GestureDetector(
      onTap: () => _showDetails(p),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: adminCardDeco(),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _thumb(_imgUrl(p['image_url']), onFail: () {
            if (mounted && _broken.add(_s(p['id']))) setState(() {});
          }),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_s(p['name']).isEmpty ? 'Unnamed product' : _s(p['name']),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            Text('Rs. $price${_s(p['category']).isEmpty ? '' : ' · ${_s(p['category'])}'}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            Row(children: [
              const Icon(Icons.storefront_rounded, size: 13, color: AppColors.primary),
              const SizedBox(width: 4),
              Expanded(child: Text(
                  v.storeName.isEmpty ? v.vendorName : '${v.storeName} · ${v.vendorName}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
            ]),
            if (v.storeDescription.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(v.storeDescription, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
              ),
          ])),
          const SizedBox(width: 8),
          adminPill(avail ? 'Available' : 'Unavailable',
              avail ? AppColors.success : AppColors.warning),
        ]),
      ),
    );
  }

  void _showDetails(Map<String, dynamic> p) {
    final v = _vendor(p);
    final avail = p['is_available'] != false;
    Get.bottomSheet(
      AdminSheet(children: [
        Row(children: [
          _thumb(_imgUrl(p['image_url']), size: 84),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_s(p['name']), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
            const SizedBox(height: 4),
            adminPill(avail ? 'Available' : 'Unavailable',
                avail ? AppColors.success : AppColors.warning),
          ])),
        ]),
        const SizedBox(height: 16),
        adminInfoRow('Price', 'Rs. ${_s(p['price'])}'),
        adminInfoRow('Category', _s(p['category'])),
        adminInfoRow('Description', _s(p['description'])),
        const Divider(height: 28),
        const Text('Vendor & store',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        const SizedBox(height: 6),
        adminInfoRow('Vendor', v.vendorName),
        adminInfoRow('Email', v.email),
        adminInfoRow('Store name', v.storeName),
        adminInfoRow('Store desc', v.storeDescription),
        adminInfoRow('Address', v.storeAddress),
      ]),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }
}

class _VendorInfo {
  final String id, vendorName, email, storeName, storeDescription, storeAddress;
  _VendorInfo({
    required this.id, required this.vendorName, required this.email,
    required this.storeName, required this.storeDescription,
    required this.storeAddress,
  });
}