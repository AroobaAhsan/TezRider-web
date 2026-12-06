import 'package:supabase_flutter/supabase_flutter.dart';

/// Finds the `users` row for the signed-in account.
///
/// Old code used `.eq('email', ...)` or `.ilike(...).maybeSingle()`:
///  * `.eq` is case-sensitive, so "Zoha@gmail.com" in the table never matched
///    the "zoha@gmail.com" the login returned -> no products / no orders.
///  * `.maybeSingle()` THROWS when 2 rows match (duplicate accounts), the
///    screen swallowed the error and showed "No products yet".
/// This helper matches case-insensitively, never throws on duplicates, and
/// picks the vendor row (lowest id) when more than one row exists.
class UserLookup {
  static String _escape(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

  static Future<Map<String, dynamic>?> byEmail(String? email,
      {String columns = 'id'}) async {
    if (email == null || email.trim().isEmpty) return null;
    final db = Supabase.instance.client;
    final sel = columns.trim() == '*' ? '*' : '$columns, id, role';
    final rows = await db
        .from('users')
        .select(sel)
        .ilike('email', _escape(email.trim())) as List;
    if (rows.isEmpty) return null;
    final list = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    list.sort((a, b) {
      final av = a['role'] == 'vendor' ? 0 : 1;
      final bv = b['role'] == 'vendor' ? 0 : 1;
      if (av != bv) return av.compareTo(bv);
      return ((a['id'] ?? 0) as num).compareTo((b['id'] ?? 0) as num);
    });
    return list.first;
  }

  /// Row of the currently signed-in user (null when signed out / not found).
  static Future<Map<String, dynamic>?> current({String columns = 'id'}) =>
      byEmail(Supabase.instance.client.auth.currentUser?.email,
          columns: columns);
}