import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Result of a server-side order workflow call.
class WorkflowResult {
  final bool success;
  final String message;
  final Map<String, dynamic> data;

  const WorkflowResult(this.success, this.message, [this.data = const {}]);

  factory WorkflowResult.fromResponse(dynamic res, {String fallback = 'Done.'}) {
    if (res is Map) {
      final map = Map<String, dynamic>.from(res);
      return WorkflowResult(
        map['success'] == true,
        (map['message'] ?? (map['success'] == true ? fallback : 'Request failed.')).toString(),
        map,
      );
    }
    return const WorkflowResult(false, 'Unexpected response from server.');
  }
}

/// Vendor side of the order workflow. Same server functions the mobile app
/// uses, so an order moves the same way whether the vendor works in the app
/// or in the portal (accept / reject / preparing / ready → rider search).
class OrderWorkflowService {
  OrderWorkflowService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static const _notDeployed =
      'The order workflow backend is not deployed yet. Run migrations/order_workflow_v3_migration.sql in Supabase.';

  static int? _id(dynamic v) => v is int ? v : int.tryParse(v?.toString() ?? '');

  /// [action] is one of: accept, reject, preparing, ready.
  static Future<WorkflowResult> vendorUpdate(
    dynamic orderId,
    String action, {
    String? reason,
    double? lat,
    double? lng,
  }) async {
    try {
      final res = await _db.rpc('vendor_update_order_status', params: {
        'p_order_id': _id(orderId),
        'p_action': action,
        'p_reason': reason,
        'p_lat': lat,
        'p_lng': lng,
      });
      return WorkflowResult.fromResponse(res);
    } on PostgrestException catch (e) {
      debugPrint('vendor_update_order_status failed: ${e.code} ${e.message}');
      if (e.code == 'PGRST202' || e.code == '42883') {
        return const WorkflowResult(false, _notDeployed);
      }
      return WorkflowResult(false, e.message);
    } catch (e) {
      debugPrint('vendor_update_order_status failed: $e');
      return const WorkflowResult(false, 'Network error. Please try again.');
    }
  }
}
