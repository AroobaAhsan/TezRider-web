import 'package:supabase_flutter/supabase_flutter.dart';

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

  static Future<Map<String, dynamic>?> current({String columns = 'id'}) =>
      byEmail(Supabase.instance.client.auth.currentUser?.email,
          columns: columns);
}