import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/value_parsing.dart';

/// Rider earnings, commission, COD cash and payouts.
/// Server side: rider_payouts_migration.sql (same database for app + portal).

const String kRiderFinanceNotInstalled =
    'Rider payout module is not installed on the database yet. '
    'Run rider_payouts_migration.sql in the Supabase SQL editor.';

class RiderFinanceRow {
  final String riderUserId, name, phone;
  final int orders, codOrders, onlineOrders;
  final double gross, commission, net;

  /// Earnings the rider kept from COD cash (already received).
  final double codKept;

  /// Online-order earnings: not in a payout / in a pending payout / paid out.
  final double unpaid, inProcess, paidOut;

  /// COD cash still with the rider (owed to the company), all time.
  final double codCashCollected, codDue, codSettled;

  const RiderFinanceRow({
    required this.riderUserId,
    this.name = '',
    this.phone = '',
    this.orders = 0,
    this.codOrders = 0,
    this.onlineOrders = 0,
    this.gross = 0,
    this.commission = 0,
    this.net = 0,
    this.codKept = 0,
    this.unpaid = 0,
    this.inProcess = 0,
    this.paidOut = 0,
    this.codCashCollected = 0,
    this.codDue = 0,
    this.codSettled = 0,
  });

  factory RiderFinanceRow.fromJson(Map j) => RiderFinanceRow(
        riderUserId: '${j['rider_user_id'] ?? ''}',
        name: (j['rider_name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        orders: asInt(j['orders']),
        codOrders: asInt(j['cod_orders']),
        onlineOrders: asInt(j['online_orders']),
        gross: asDouble(j['gross']),
        commission: asDouble(j['commission']),
        net: asDouble(j['net']),
        codKept: asDouble(j['cod_kept']),
        unpaid: asDouble(j['unpaid']),
        inProcess: asDouble(j['in_process']),
        paidOut: asDouble(j['paid_out']),
        codCashCollected: asDouble(j['cod_cash_collected']),
        codDue: asDouble(j['cod_due']),
        codSettled: asDouble(j['cod_settled']),
      );

  /// Received by the rider: paid-out online earnings + earnings kept from COD.
  double get paid => round2(paidOut + codKept);

  String get displayName => name.isNotEmpty ? name : 'Rider #$riderUserId';

  RiderFinanceRow operator +(RiderFinanceRow o) => RiderFinanceRow(
        riderUserId: '',
        orders: orders + o.orders,
        codOrders: codOrders + o.codOrders,
        onlineOrders: onlineOrders + o.onlineOrders,
        gross: round2(gross + o.gross),
        commission: round2(commission + o.commission),
        net: round2(net + o.net),
        codKept: round2(codKept + o.codKept),
        unpaid: round2(unpaid + o.unpaid),
        inProcess: round2(inProcess + o.inProcess),
        paidOut: round2(paidOut + o.paidOut),
        codCashCollected: round2(codCashCollected + o.codCashCollected),
        codDue: round2(codDue + o.codDue),
        codSettled: round2(codSettled + o.codSettled),
      );
}

class AdminRiderFinance {
  final double commissionPercent;
  final List<RiderFinanceRow> riders;
  const AdminRiderFinance(this.commissionPercent, this.riders);

  RiderFinanceRow get totals => riders.fold(const RiderFinanceRow(riderUserId: ''), (a, r) => a + r);
}

class RiderPayout {
  final String id, riderUserId, status, method;
  final double amount, gross, commission;
  final int entryCount;
  final String? reference, note, failureReason;
  final DateTime? createdAt, processedAt, completedAt;

  const RiderPayout({
    required this.id,
    required this.riderUserId,
    required this.status,
    required this.method,
    required this.amount,
    required this.gross,
    required this.commission,
    required this.entryCount,
    this.reference,
    this.note,
    this.failureReason,
    this.createdAt,
    this.processedAt,
    this.completedAt,
  });

  factory RiderPayout.fromJson(Map j) => RiderPayout(
        id: '${j['id']}',
        riderUserId: '${j['rider_user_id'] ?? ''}',
        status: (j['status'] ?? 'pending').toString().toLowerCase(),
        method: (j['method'] ?? '').toString(),
        amount: asDouble(j['amount']),
        gross: asDouble(j['gross_amount']),
        commission: asDouble(j['commission_amount']),
        entryCount: asInt(j['entry_count']),
        reference: j['reference']?.toString(),
        note: j['note']?.toString(),
        failureReason: j['failure_reason']?.toString(),
        createdAt: asLocalDateTime(j['created_at']),
        processedAt: asLocalDateTime(j['processed_at']),
        completedAt: asLocalDateTime(j['completed_at']),
      );

  bool get isOpen => status == 'pending' || status == 'processing';
}

class RiderEarningOrder {
  final String orderId;
  final DateTime? deliveredAt;
  final bool isCod;
  final double cash, deliveryCharge, commission, earning;
  final String? payoutId, payoutStatus;

  const RiderEarningOrder({
    required this.orderId,
    required this.deliveredAt,
    required this.isCod,
    required this.cash,
    required this.deliveryCharge,
    required this.commission,
    required this.earning,
    this.payoutId,
    this.payoutStatus,
  });

  factory RiderEarningOrder.fromJson(Map j) => RiderEarningOrder(
        orderId: '${j['order_id']}',
        deliveredAt: asLocalDateTime(j['delivered_at']),
        isCod: j['is_cod'] == true,
        cash: asDouble(j['cash_collected']),
        deliveryCharge: asDouble(j['delivery_charge']),
        commission: asDouble(j['commission']),
        earning: asDouble(j['earning']),
        payoutId: j['payout_id']?.toString(),
        payoutStatus: j['payout_status']?.toString(),
      );

  /// kept_cod | unpaid | in_process | paid
  String get settlement {
    if (isCod) return 'kept_cod';
    if (payoutId == null) return 'unpaid';
    return payoutStatus == 'completed' ? 'paid' : 'in_process';
  }
}

class RiderFinanceResult {
  final bool ok;
  final String message;
  const RiderFinanceResult(this.ok, this.message);
}

class RiderFinanceService {
  RiderFinanceService._();
  static SupabaseClient get _db => Supabase.instance.client;

  static bool _isMissing(Object e) =>
      e is PostgrestException &&
      (e.code == 'PGRST202' ||
          e.code == 'PGRST205' ||
          e.code == '42883' ||
          e.code == '42P01' ||
          e.message.contains('Could not find the function') ||
          e.message.contains('Could not find the table'));

  static String _msg(Object e) {
    if (_isMissing(e)) return kRiderFinanceNotInstalled;
    return e is PostgrestException ? e.message : e.toString();
  }

  static Future<RiderFinanceResult> _write(String fn, Map<String, dynamic> params) async {
    try {
      final res = await _db.rpc(fn, params: params);
      if (res is Map) return RiderFinanceResult(res['success'] == true, (res['message'] ?? '').toString());
      return const RiderFinanceResult(false, 'Unexpected response from the server.');
    } catch (e) {
      return RiderFinanceResult(false, _msg(e));
    }
  }

  static Future<AdminRiderFinance> adminSummary({DateTime? from, DateTime? to}) async {
    try {
      final res = await _db.rpc('admin_rider_finance_summary', params: {
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      });
      if (res is! Map) throw 'Unexpected response from the server.';
      if (res['success'] != true) throw (res['message'] ?? 'Could not load rider finance.').toString();
      return AdminRiderFinance(
        asDouble(res['commission_percent'], 10),
        (res['riders'] as List? ?? const []).map((e) => RiderFinanceRow.fromJson(e as Map)).toList(),
      );
    } catch (e) {
      throw _msg(e);
    }
  }

  /// Null when the module is not installed yet.
  static Future<RiderFinanceRow?> mySummary() async {
    try {
      final res = await _db.rpc('get_my_rider_finance_summary');
      if (res is Map && res['success'] == true) return RiderFinanceRow.fromJson(res);
      return null;
    } catch (e) {
      if (_isMissing(e)) return null;
      rethrow;
    }
  }

  static Future<List<RiderPayout>> payouts({String? riderUserId, int limit = 300}) async {
    try {
      var q = _db.from('rider_payouts').select();
      if (riderUserId != null) q = q.eq('rider_user_id', int.parse(riderUserId));
      final rows = await q.order('created_at', ascending: false).limit(limit) as List;
      return rows.map((e) => RiderPayout.fromJson(e as Map)).toList();
    } catch (e) {
      throw _msg(e);
    }
  }

  static Future<List<RiderEarningOrder>> orders({String? riderUserId, String? payoutId}) async {
    try {
      final res = await _db.rpc('get_rider_earning_orders', params: {
        'p_rider_user_id': riderUserId == null ? null : int.parse(riderUserId),
        'p_payout_id': payoutId == null ? null : int.parse(payoutId),
      });
      if (res is Map && res['success'] == true) {
        return (res['orders'] as List? ?? const []).map((e) => RiderEarningOrder.fromJson(e as Map)).toList();
      }
      throw (res is Map ? res['message'] : null)?.toString() ?? 'Could not load orders.';
    } catch (e) {
      throw _msg(e);
    }
  }

  static Future<RiderFinanceResult> createPayout({
    required String riderUserId,
    required String method,
    String? note,
    required String idempotencyKey,
  }) =>
      _write('admin_create_rider_payout', {
        'p_rider_user_id': int.parse(riderUserId),
        'p_method': method,
        'p_note': note,
        'p_idempotency_key': idempotencyKey,
      });

  static Future<RiderFinanceResult> updatePayoutStatus({
    required String payoutId,
    required String status,
    String? reference,
    String? note,
  }) =>
      _write('admin_update_rider_payout_status', {
        'p_payout_id': int.parse(payoutId),
        'p_status': status,
        'p_reference': reference,
        'p_note': note,
      });

  /// COD cash handed over by the rider (existing admin_record_cod_settlement).
  static Future<RiderFinanceResult> recordCodCash({
    required String riderUserId,
    required double amount,
    String method = 'cash',
    String? reference,
    String? note,
  }) =>
      _write('admin_record_cod_settlement', {
        'p_rider_id': int.parse(riderUserId),
        'p_amount': amount,
        'p_method': method,
        'p_reference': reference,
        'p_note': note,
      });
}
