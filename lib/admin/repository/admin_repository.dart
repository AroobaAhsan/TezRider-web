import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/admin_models.dart';
import '../../utils/product_variants.dart';

/// All admin database access lives here (no UI code), so a future web
/// portal can reuse this file unchanged.
class AdminRepository {
  final SupabaseClient _db = Supabase.instance.client;

  Stream<List<Map<String, dynamic>>> usersStream() =>
      _db.from('users').stream(primaryKey: ['id']);
  Stream<List<Map<String, dynamic>>> ordersStream() =>
      _db.from('orders').stream(primaryKey: ['id']);
  Stream<List<Map<String, dynamic>>> disputesStream() =>
      _db.from('disputes').stream(primaryKey: ['id']);

  /// Products / vendors do NOT need Realtime: load once, then refresh every
  /// 15s. (Supabase .stream() throws RealtimeSubscribeException when the table
  /// is not in the `supabase_realtime` publication.)
  Stream<List<Map<String, dynamic>>> productsStream() => _poll('products');
  Stream<List<Map<String, dynamic>>> vendorsStream() => _poll('vendors');

  Stream<List<Map<String, dynamic>>> _poll(String table) async* {
    yield await fetch(table);
    yield* Stream.periodic(const Duration(seconds: 15))
        .asyncMap((_) => fetch(table));
  }

  Future<List<Map<String, dynamic>>> fetch(String table) async {
    final rows = await _db.from(table).select().order('id', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  // ---- secure server-side actions (SECURITY DEFINER functions) ----
  Future<void> setUserStatus(String userId, String status, String reason) =>
      _db.rpc('admin_set_user_status', params: {
        'p_user_id': int.parse(userId), 'p_status': status, 'p_reason': reason,
      });

  Future<void> cancelOrder(String orderId, String reason) =>
      _db.rpc('admin_cancel_order',
          params: {'p_order_id': int.parse(orderId), 'p_reason': reason});

  Future<void> reassignOrder(String orderId, String riderId, String reason) =>
      _db.rpc('admin_reassign_order', params: {
        'p_order_id': int.parse(orderId),
        'p_rider_id': int.parse(riderId),
        'p_reason': reason,
      });

  /// 'complete' = close the order after review, 'redeliver' = reopen with a new OTP.
  Future<void> resolveDeliveryException(String orderId, String decision, String notes) async {
    final r = await _db.rpc('admin_resolve_delivery_exception', params: {
      'p_order_id': int.parse(orderId), 'p_decision': decision, 'p_notes': notes,
    });
    if (r is Map && r['success'] != true) {
      throw Exception((r['message'] ?? 'Could not resolve the exception.').toString());
    }
  }

  Future<void> resolveDispute(String id, String resolution, String reason) =>
      _db.rpc('admin_resolve_dispute', params: {
        'p_dispute_id': int.parse(id), 'p_resolution': resolution, 'p_reason': reason,
      });

  // ---- read helpers ----
  Future<List<AuditEntry>> history(String targetType, String targetId) async {
    try {
      final rows = await _db
          .from('admin_audit_log')
          .select()
          .eq('target_type', targetType)
          .eq('target_id', targetId)
          .order('created_at', ascending: false)
          .limit(30);
      return rows.map<AuditEntry>((e) => AuditEntry.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Items of an order: vendor_orders -> order_items -> products.
  Future<List<Map<String, dynamic>>> orderItems(String orderId) async {
    try {
      Future<List> fetch(String itemCols) => _db
          .from('vendor_orders')
          .select('id, sub_total, order_items($itemCols)')
          .eq('order_id', int.parse(orderId));
      List rows;
      try {
        rows = await fetch('quantity, price_at_time, selected_size, selected_color, products(name)');
      } catch (_) {
        // Size / colour columns not added yet.
        rows = await fetch('quantity, price_at_time, products(name)');
      }
      final out = <Map<String, dynamic>>[];
      for (final vo in rows) {
        for (final it in (vo['order_items'] as List? ?? [])) {
          final base = (it['products'] is Map ? it['products']['name'] : null) ?? 'Item';
          final variant = ProductVariants.describe(
            size: it['selected_size']?.toString(),
            color: it['selected_color']?.toString(),
          );
          out.add({
            'name': variant.isEmpty ? base : '$base [$variant]',
            'qty': it['quantity'] ?? 1,
            'price': it['price_at_time'] ?? 0,
          });
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }
}