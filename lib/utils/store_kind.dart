import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Which kind of store a vendor runs. Add-ons (extra cheese, drinks, toppings
/// …) are only for food and ice cream stores. The same rule is enforced on the
/// server by public.tez_vendor_is_food (migrations/addons_food_stores_only.sql).
class StoreKind {
  StoreKind._();

  static final RegExp _food = RegExp(
    r'(food|ice ?cream|restaurant|cafe|café|bakery|dessert|kitchen|pizza|burger|biryani|bbq|sweets)',
    caseSensitive: false,
  );

  /// True when a category / store type text means a food or ice cream store.
  static bool isFoodText(String? text) => _food.hasMatch((text ?? '').trim());

  /// The store category chosen by the vendor wins. Only when no category is set
  /// are the product categories and the store name used.
  static Future<bool> isFoodVendor(dynamic vendorId) async {
    if (vendorId == null) return false;
    final db = Supabase.instance.client;
    String category = '';
    String storeName = '';
    try {
      final v = await db.from('vendors').select().eq('user_id', vendorId).order('id').limit(1) as List;
      if (v.isNotEmpty) {
        final row = Map<String, dynamic>.from(v.first as Map);
        category = (row['category'] ?? '').toString().trim();
        storeName = (row['store_name'] ?? '').toString();
      }
    } catch (e) {
      debugPrint('StoreKind vendors: $e');
    }
    if (category.isEmpty) {
      try {
        final u = await db.from('users').select().eq('id', vendorId).maybeSingle();
        if (u != null) {
          category = (u['store_type'] ?? u['category'] ?? '').toString().trim();
          if (storeName.isEmpty) storeName = (u['store_name'] ?? u['name'] ?? '').toString();
        }
      } catch (e) {
        debugPrint('StoreKind users: $e');
      }
    }
    if (category.isNotEmpty) return isFoodText(category);

    try {
      final rows = await db.from('products').select('category').eq('vendor_id', vendorId) as List;
      if (rows.any((r) => isFoodText((r as Map)['category']?.toString()))) return true;
    } catch (e) {
      debugPrint('StoreKind products: $e');
    }
    return isFoodText(storeName);
  }
}
