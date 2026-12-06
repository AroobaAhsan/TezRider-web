import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/value_parsing.dart';

/// Vendor commission, earnings ledger and payout management.
///
/// All money figures shown in the portal come from the server
/// (vendor_commission_ledger + vendor_payouts, see
/// vendor_commission_payouts_migration.sql). The pure helpers below mirror the
/// SQL rounding rules so previews and tests match what the database stores.

/// Thrown / reported when the migration has not been run on Supabase yet.
const String kVendorFinanceNotInstalled =
    'Vendor commission module is not installed on the database yet. '
    'Run vendor_commission_payouts_migration.sql in the Supabase SQL editor.';

class VendorCommissionSplit {
  final double gross;
  final double rate;
  final double commission;
  final double net;
  const VendorCommissionSplit(this.gross, this.rate, this.commission, this.net);
}

/// Rounding identical to tz_sync_vendor_ledger():
/// commission = round(gross * rate / 100, 2); net = gross - commission.
VendorCommissionSplit computeVendorCommission(double gross, double ratePercent) {
  final g = round2(gross < 0 ? 0 : gross);
  final r = round2(ratePercent.clamp(0.0, 100.0));
  var c = round2(g * r / 100.0);
  if (c > g) c = g;
  return VendorCommissionSplit(g, r, c, round2(g - c));
}

/// Mirrors the server's eligibility rule (master order delivered, payment not
/// failed/refunded, this vendor's part not cancelled/rejected, amount > 0).
bool isVendorOrderEligibleForEarnings({
  required String orderStatus,
  required String paymentStatus,
  required String vendorOrderStatus,
  required double subTotal,
}) {
  final os = orderStatus.toLowerCase().trim();
  final ps = paymentStatus.toLowerCase().trim();
  final vs = vendorOrderStatus.toLowerCase().trim();
  if (os != 'delivered') return false;
  if (ps == 'failed' || ps == 'refunded') return false;
  if (const {'cancelled', 'prescription_rejected', 'refunded', 'failed'}.contains(vs)) return false;
  return subTotal > 0;
}

/// Allowed admin transitions for a ledger-linked payout (same as the RPC).
bool canTransitionPayout(String from, String to) {
  final f = from.toLowerCase();
  final t = to.toLowerCase();
  if (f == 'pending') return const {'processing', 'completed', 'failed', 'cancelled'}.contains(t);
  if (f == 'processing') return const {'completed', 'failed', 'cancelled'}.contains(t);
  return false;
}

class VendorFinanceTotals {
  final int orders;
  final double gross, commission, net, unpaid, inProcess, paid;
  final int reversedOrders;
  final double reversedAfterPaid, manualPaid;
  final int manualCount;

  const VendorFinanceTotals({
    this.orders = 0,
    this.gross = 0,
    this.commission = 0,
    this.net = 0,
    this.unpaid = 0,
    this.inProcess = 0,
    this.paid = 0,
    this.reversedOrders = 0,
    this.reversedAfterPaid = 0,
    this.manualPaid = 0,
    this.manualCount = 0,
  });

  factory VendorFinanceTotals.fromJson(Map j) => VendorFinanceTotals(
        orders: asInt(j['orders']),
        gross: asDouble(j['gross']),
        commission: asDouble(j['commission']),
        net: asDouble(j['net']),
        unpaid: asDouble(j['unpaid']),
        inProcess: asDouble(j['in_process']),
        paid: asDouble(j['paid']),
        reversedOrders: asInt(j['reversed_orders']),
        reversedAfterPaid: asDouble(j['reversed_after_paid']),
        manualPaid: asDouble(j['manual_paid']),
        manualCount: asInt(j['manual_count']),
      );

  VendorFinanceTotals operator +(VendorFinanceTotals o) => VendorFinanceTotals(
        orders: orders + o.orders,
        gross: round2(gross + o.gross),
        commission: round2(commission + o.commission),
        net: round2(net + o.net),
        unpaid: round2(unpaid + o.unpaid),
        inProcess: round2(inProcess + o.inProcess),
        paid: round2(paid + o.paid),
        reversedOrders: reversedOrders + o.reversedOrders,
        reversedAfterPaid: round2(reversedAfterPaid + o.reversedAfterPaid),
        manualPaid: round2(manualPaid + o.manualPaid),
        manualCount: manualCount + o.manualCount,
      );
}

class VendorFinanceRow {
  final String vendorUserId;
  final String vendorName;
  final String storeName;
  final double commissionRate;
  final bool hasOverride;
  final VendorFinanceTotals totals;

  const VendorFinanceRow({
    required this.vendorUserId,
    required this.vendorName,
    required this.storeName,
    required this.commissionRate,
    required this.hasOverride,
    required this.totals,
  });

  factory VendorFinanceRow.fromJson(Map j) => VendorFinanceRow(
        vendorUserId: '${j['vendor_user_id'] ?? ''}',
        vendorName: (j['vendor_name'] ?? '').toString(),
        storeName: (j['store_name'] ?? '').toString(),
        commissionRate: asDouble(j['commission_rate']),
        hasOverride: j['rate_source'] == 'vendor_override',
        totals: VendorFinanceTotals.fromJson(j),
      );

  String get displayName =>
      storeName.isNotEmpty ? storeName : (vendorName.isNotEmpty ? vendorName : 'Vendor #$vendorUserId');
}

class AdminVendorFinance {
  final double defaultPercent;
  final List<VendorFinanceRow> vendors;
  const AdminVendorFinance(this.defaultPercent, this.vendors);

  VendorFinanceTotals get totals =>
      vendors.fold(const VendorFinanceTotals(), (a, v) => a + v.totals);
}

class MyVendorFinance {
  final double commissionRate;
  final bool hasOverride;
  final VendorFinanceTotals totals;
  final double inProgressGross;
  final int inProgressOrders;
  final double inProgressEstNet;

  const MyVendorFinance({
    required this.commissionRate,
    required this.hasOverride,
    required this.totals,
    required this.inProgressGross,
    required this.inProgressOrders,
    required this.inProgressEstNet,
  });

  factory MyVendorFinance.fromJson(Map j) => MyVendorFinance(
        commissionRate: asDouble(j['commission_rate']),
        hasOverride: j['rate_source'] == 'vendor_override',
        totals: VendorFinanceTotals.fromJson(j),
        inProgressGross: asDouble(j['in_progress_gross']),
        inProgressOrders: asInt(j['in_progress_orders']),
        inProgressEstNet: asDouble(j['in_progress_est_net']),
      );
}

class VendorLedgerEntry {
  final String id, vendorOrderId, orderId, vendorUserId;
  final double gross, rate, commission, net;
  final String rateSource, status;
  final String? reversalReason, payoutId;
  final DateTime? earnedAt, reversedAt;

  /// Filled in by the service from the linked payout (null = not in a payout).
  String? payoutStatus;

  VendorLedgerEntry({
    required this.id,
    required this.vendorOrderId,
    required this.orderId,
    required this.vendorUserId,
    required this.gross,
    required this.rate,
    required this.commission,
    required this.net,
    required this.rateSource,
    required this.status,
    this.reversalReason,
    this.payoutId,
    this.earnedAt,
    this.reversedAt,
    this.payoutStatus,
  });

  factory VendorLedgerEntry.fromJson(Map j) => VendorLedgerEntry(
        id: '${j['id']}',
        vendorOrderId: '${j['vendor_order_id']}',
        orderId: '${j['order_id']}',
        vendorUserId: '${j['vendor_user_id']}',
        gross: asDouble(j['gross_amount']),
        rate: asDouble(j['commission_rate']),
        commission: asDouble(j['commission_amount']),
        net: asDouble(j['net_amount']),
        rateSource: (j['rate_source'] ?? 'platform_default').toString(),
        status: (j['status'] ?? 'earned').toString(),
        reversalReason: j['reversal_reason']?.toString(),
        payoutId: j['payout_id']?.toString(),
        earnedAt: asLocalDateTime(j['earned_at']),
        reversedAt: asLocalDateTime(j['reversed_at']),
      );

  bool get isReversed => status == 'reversed';

  /// unpaid | in_process | paid | reversed | reversed_after_paid
  String get settlement {
    if (isReversed) return payoutStatus == 'completed' ? 'reversed_after_paid' : 'reversed';
    if (payoutId == null) return 'unpaid';
    if (payoutStatus == 'completed') return 'paid';
    return 'in_process';
  }
}

class VendorPayout {
  final String id, vendorUserId;
  final double amount, gross, commission;
  final int entryCount;
  final String status, source, method;
  final String? reference, note, failureReason;
  final DateTime? createdAt, processedAt, completedAt, periodStart, periodEnd;

  const VendorPayout({
    required this.id,
    required this.vendorUserId,
    required this.amount,
    required this.gross,
    required this.commission,
    required this.entryCount,
    required this.status,
    required this.source,
    required this.method,
    this.reference,
    this.note,
    this.failureReason,
    this.createdAt,
    this.processedAt,
    this.completedAt,
    this.periodStart,
    this.periodEnd,
  });

  factory VendorPayout.fromJson(Map j) => VendorPayout(
        id: '${j['id']}',
        vendorUserId: '${j['vendor_user_id'] ?? ''}',
        amount: asDouble(j['amount']),
        gross: asDouble(j['gross_amount']),
        commission: asDouble(j['commission_amount']),
        entryCount: asInt(j['entry_count']),
        status: (j['status'] ?? 'completed').toString().toLowerCase(),
        source: (j['source'] ?? 'manual').toString().toLowerCase(),
        method: (j['method'] ?? '').toString(),
        reference: j['reference']?.toString(),
        note: j['note']?.toString(),
        failureReason: j['failure_reason']?.toString(),
        createdAt: asLocalDateTime(j['created_at']),
        processedAt: asLocalDateTime(j['processed_at']),
        completedAt: asLocalDateTime(j['completed_at']),
        periodStart: asLocalDateTime(j['period_start']),
        periodEnd: asLocalDateTime(j['period_end']),
      );

  bool get isManual => source == 'manual';
  bool get isOpen => !isManual && (status == 'pending' || status == 'processing');
}

class VendorCommissionOverride {
  final String vendorUserId;
  final double percent;
  final String? note;
  const VendorCommissionOverride(this.vendorUserId, this.percent, this.note);
}

/// Result of a write RPC: [ok] + human message from the server.
class FinanceResult {
  final bool ok;
  final String message;
  const FinanceResult(this.ok, this.message);
}

class VendorFinanceService {
  VendorFinanceService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static bool _isMissing(Object e) {
    if (e is PostgrestException) {
      return e.code == 'PGRST202' ||
          e.code == 'PGRST205' ||
          e.code == '42883' ||
          e.code == '42P01' ||
          e.message.contains('Could not find the function') ||
          e.message.contains('Could not find the table');
    }
    return false;
  }

  static String _msg(Object e) {
    if (_isMissing(e)) return kVendorFinanceNotInstalled;
    return e is PostgrestException ? e.message : e.toString();
  }

  static Future<FinanceResult> _write(String fn, Map<String, dynamic> params) async {
    try {
      final res = await _db.rpc(fn, params: params);
      if (res is Map) {
        return FinanceResult(res['success'] == true, (res['message'] ?? '').toString());
      }
      return const FinanceResult(false, 'Unexpected response from the server.');
    } catch (e) {
      return FinanceResult(false, _msg(e));
    }
  }

  // ───────────── admin ─────────────

  static Future<AdminVendorFinance> adminSummary({DateTime? from, DateTime? to}) async {
    try {
      final res = await _db.rpc('admin_vendor_finance_summary', params: {
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      });
      if (res is! Map) throw 'Unexpected response from the server.';
      if (res['success'] != true) throw (res['message'] ?? 'Could not load finance summary.').toString();
      final list = (res['vendors'] as List? ?? const [])
          .map((e) => VendorFinanceRow.fromJson(e as Map))
          .toList();
      return AdminVendorFinance(asDouble(res['default_percent']), list);
    } catch (e) {
      throw _msg(e);
    }
  }

  static Future<List<VendorCommissionOverride>> adminOverrides() async {
    try {
      final res = await _db.rpc('admin_get_vendor_commission_config');
      if (res is Map && res['success'] == true) {
        return (res['overrides'] as List? ?? const [])
            .map((e) => VendorCommissionOverride(
                  '${(e as Map)['vendor_user_id']}',
                  asDouble(e['commission_percent']),
                  e['note']?.toString(),
                ))
            .toList();
      }
    } catch (e) {
      debugPrint('adminOverrides: $e');
    }
    return const [];
  }

  static Future<FinanceResult> setDefaultRate(double percent) =>
      _write('admin_set_vendor_commission_default', {'p_percent': percent});

  /// [percent] null clears the override (vendor goes back to the default).
  static Future<FinanceResult> setVendorRate(String vendorUserId, double? percent, {String? note}) =>
      _write('admin_set_vendor_commission_override', {
        'p_vendor_user_id': int.parse(vendorUserId),
        'p_percent': percent,
        'p_note': note,
      });

  static Future<FinanceResult> reconcile() => _write('admin_reconcile_vendor_ledger', {});

  static Future<FinanceResult> createPayout({
    required String vendorUserId,
    required String method,
    String? note,
    required String idempotencyKey,
  }) =>
      _write('admin_create_vendor_payout', {
        'p_vendor_user_id': int.parse(vendorUserId),
        'p_method': method,
        'p_note': note,
        'p_idempotency_key': idempotencyKey,
      });

  static Future<FinanceResult> updatePayoutStatus({
    required String payoutId,
    required String status,
    String? reference,
    String? note,
  }) =>
      _write('admin_update_vendor_payout_status', {
        'p_payout_id': int.parse(payoutId),
        'p_status': status,
        'p_reference': reference,
        'p_note': note,
      });

  static Future<List<VendorPayout>> payouts({String? vendorUserId, int limit = 300}) async {
    try {
      var q = _db.from('vendor_payouts').select();
      if (vendorUserId != null) q = q.eq('vendor_user_id', int.parse(vendorUserId));
      final rows = await q.order('created_at', ascending: false).limit(limit) as List;
      return rows.map((e) => VendorPayout.fromJson(e as Map)).toList();
    } catch (e) {
      throw _msg(e);
    }
  }

  /// Ledger rows (RLS limits vendors to their own). Payout status is attached.
  static Future<List<VendorLedgerEntry>> ledger({
    String? vendorUserId,
    String? payoutId,
    int limit = 500,
  }) async {
    try {
      var q = _db.from('vendor_commission_ledger').select();
      if (vendorUserId != null) q = q.eq('vendor_user_id', int.parse(vendorUserId));
      if (payoutId != null) q = q.eq('payout_id', int.parse(payoutId));
      final rows = await q.order('earned_at', ascending: false).limit(limit) as List;
      final list = rows.map((e) => VendorLedgerEntry.fromJson(e as Map)).toList();

      final ids = list.map((e) => e.payoutId).whereType<String>().toSet().toList();
      if (ids.isNotEmpty) {
        try {
          final pr = await _db
              .from('vendor_payouts')
              .select('id, status')
              .inFilter('id', ids.map(int.parse).toList()) as List;
          final m = {for (final p in pr) '${p['id']}': (p['status'] ?? '').toString()};
          for (final e in list) {
            if (e.payoutId != null) e.payoutStatus = m[e.payoutId];
          }
        } catch (_) {/* settlement falls back to "in process" */}
      }
      return list;
    } catch (e) {
      throw _msg(e);
    }
  }

  // ───────────── vendor ─────────────

  /// Null when the module is not installed (caller keeps the legacy view).
  static Future<MyVendorFinance?> mySummary() async {
    try {
      final res = await _db.rpc('get_my_vendor_finance_summary');
      if (res is Map && res['success'] == true) return MyVendorFinance.fromJson(res);
      if (res is Map) throw (res['message'] ?? 'Could not load earnings.').toString();
      return null;
    } catch (e) {
      if (_isMissing(e)) return null;
      rethrow;
    }
  }
}
