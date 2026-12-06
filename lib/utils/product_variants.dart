import 'package:flutter/material.dart';

/// Sizes and colours a vendor can tick for clothes, shoes, etc.
/// Stored on `products.sizes` / `products.colors`; the customer's pick is
/// stored on `order_items.selected_size` / `selected_color`. Same lists as
/// the mobile app.
class ProductVariants {
  ProductVariants._();

  static const List<String> presetSizes = [
    'XS', 'S', 'M', 'L', 'XL', 'XXL', 'Free Size',
  ];

  /// Colour name → swatch. Vendors can also type a custom colour name.
  static const Map<String, Color> presetColors = {
    'Black': Color(0xFF111111),
    'White': Color(0xFFFFFFFF),
    'Grey': Color(0xFF9E9E9E),
    'Beige': Color(0xFFF1E3C6),
    'Brown': Color(0xFF795548),
    'Red': Color(0xFFE53935),
    'Maroon': Color(0xFF800000),
    'Pink': Color(0xFFF48FB1),
    'Peach': Color(0xFFFFB38A),
    'Orange': Color(0xFFFB8C00),
    'Yellow': Color(0xFFFDD835),
    'Green': Color(0xFF43A047),
    'Olive': Color(0xFF808000),
    'Blue': Color(0xFF1E88E5),
    'Navy': Color(0xFF1A237E),
    'Sky Blue': Color(0xFF81D4FA),
    'Purple': Color(0xFF8E24AA),
  };

  /// Categories where sizes / colours apply (the app's "fashion" family).
  static const _fashionCategories = {
    'shopping', 'fashion', 'clothing', 'clothes', 'thrift', 'preloved', 'pre-loved',
  };

  static bool isClothingCategory(String? category) =>
      _fashionCategories.contains((category ?? '').trim().toLowerCase());

  static Color? swatchOf(String name) {
    for (final e in presetColors.entries) {
      if (e.key.toLowerCase() == name.trim().toLowerCase()) return e.value;
    }
    return null;
  }

  /// Reads a text array from a database row.
  static List<String> stringList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map((e) => e?.toString().trim() ?? '').where((e) => e.isNotEmpty).toList();
  }

  /// Short label for order lines, e.g. "Size: M · Colour: Black".
  static String describe({String? size, String? color}) {
    final parts = <String>[
      if (size != null && size.isNotEmpty) 'Size: $size',
      if (color != null && color.isNotEmpty) 'Colour: $color',
    ];
    return parts.join(' · ');
  }
}
