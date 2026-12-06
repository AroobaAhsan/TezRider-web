import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/value_parsing.dart';

/// One shop category, exactly as stored in the Supabase `categories` table
/// (the same table the customer app reads): name, image_url, icon (emoji), sort_order.
class ShopCategory {
  final String name;
  final String? imageUrl;
  final String icon;
  final int sortOrder;
  const ShopCategory(this.name, {this.imageUrl, this.icon = '🛍️', this.sortOrder = 0});
}

class CategoryService {
  /// Only used when the table is empty / unreachable, so the form is never blank.
  static const List<ShopCategory> fallback = [
    ShopCategory('Food', icon: '🍔', sortOrder: 1),
    ShopCategory('Grocery', icon: '🥦', sortOrder: 2),
    ShopCategory('Pharmacy', icon: '💊', sortOrder: 3),
    ShopCategory('Thrift', icon: '👗', sortOrder: 4),
    ShopCategory('Preloved', icon: '♻️', sortOrder: 5),
    ShopCategory('Tailoring', icon: '✂️', sortOrder: 6),
    ShopCategory(
      'Ice Cream',
      imageUrl: 'https://images.unsplash.com/photo-1563805042-7684c019e1cb?w=200&h=200&fit=crop',
      icon: '🍦',
      sortOrder: 7,
    ),
  ];

  /// Categories the app no longer offers. Hidden even if a row is still in the DB.
  static const Set<String> _removed = {'gift', 'gifts'};
  static bool isRemoved(String? name) => _removed.contains((name ?? '').trim().toLowerCase());

  static List<ShopCategory>? _cache;

  /// Reads every category from the database (new ones included), sorted by sort_order.
  /// Never throws: falls back to [fallback].
  static Future<List<ShopCategory>> load({bool refresh = false}) async {
    if (!refresh && _cache != null) return _cache!;
    try {
      final rows = await Supabase.instance.client.from('categories').select();
      final list = <ShopCategory>[];
      for (final r in rows) {
        final name = (r['name'] ?? '').toString().trim();
        if (name.isEmpty || isRemoved(name)) continue;
        final img = (r['image_url'] ?? '').toString().trim();
        final icon = (r['icon'] ?? '').toString().trim();
        final so = r['sort_order'];
        list.add(ShopCategory(
          name,
          imageUrl: img.isEmpty ? null : img,
          icon: icon.isEmpty ? '🛍️' : icon,
          sortOrder: asInt(so, 9999),
        ));
      }
      final seen = list.map((c) => c.name.toLowerCase()).toSet();
      for (final f in fallback) {
        if (seen.add(f.name.toLowerCase())) {
          list.add(f);
        }
      }
      list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      _cache = list.isEmpty ? fallback : list;
    } catch (_) {
      _cache = fallback;
    }
    return _cache!;
  }

  static ShopCategory? find(String? name, List<ShopCategory> cats) {
    if (name == null) return null;
    for (final c in cats) {
      if (c.name.toLowerCase() == name.toLowerCase()) return c;
    }
    return null;
  }

  /// Emoji for a category name (works for categories added later too).
  static String emojiOf(String? name, [List<ShopCategory>? cats]) =>
      find(name, cats ?? _cache ?? fallback)?.icon ?? '📦';

  /// Round picture if the category has one, otherwise its emoji.
  static Widget avatar(ShopCategory c, {double size = 22}) {
    final emoji = Center(child: Text(c.icon, style: TextStyle(fontSize: size * 0.8)));
    final url = c.imageUrl;
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: url == null
            ? emoji
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: 120,
                placeholder: (_, _) => emoji,
                errorWidget: (_, _, _) => emoji,
              ),
      ),
    );
  }
}