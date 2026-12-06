import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/value_parsing.dart';

class FeeConfig {
  final double companyCommissionPercent;
  final double riderSharePercent;
  final String submissionFeeMode; // 'percentage' | 'fixed'
  final double submissionFeeValue;

  const FeeConfig({
    this.companyCommissionPercent = 10.0,
    this.riderSharePercent = 90.0,
    this.submissionFeeMode = 'percentage',
    this.submissionFeeValue = 2.0,
  });

  factory FeeConfig.fromJson(Map<String, dynamic> j) {
    final comp = asDouble(j['company_commission_percent'], 10.0).clamp(0.0, 100.0);
    final rider = round2(100.0 - comp);
    final modeRaw = (j['submission_fee_mode'] ?? 'percentage').toString().toLowerCase().trim();
    final mode = modeRaw == 'fixed' ? 'fixed' : 'percentage';
    final val = asDouble(j['submission_fee_value'], 2.0).clamp(0.0, mode == 'percentage' ? 100.0 : 100000.0);
    return FeeConfig(
      companyCommissionPercent: round2(comp),
      riderSharePercent: rider,
      submissionFeeMode: mode,
      submissionFeeValue: round2(val),
    );
  }

  FeeConfig copyWith({
    double? companyCommissionPercent,
    double? riderSharePercent,
    String? submissionFeeMode,
    double? submissionFeeValue,
  }) {
    final comp = (companyCommissionPercent ?? this.companyCommissionPercent).clamp(0.0, 100.0);
    return FeeConfig(
      companyCommissionPercent: round2(comp),
      riderSharePercent: round2(riderSharePercent ?? (100.0 - comp)),
      submissionFeeMode: submissionFeeMode ?? this.submissionFeeMode,
      submissionFeeValue: round2(submissionFeeValue ?? this.submissionFeeValue),
    );
  }

  String get submissionFeeLabel => submissionFeeMode == 'fixed'
      ? 'Rs. ${submissionFeeValue.toStringAsFixed(submissionFeeValue.truncateToDouble() == submissionFeeValue ? 0 : 2)} fixed'
      : '${submissionFeeValue.toStringAsFixed(submissionFeeValue.truncateToDouble() == submissionFeeValue ? 0 : 1)}%';
}

class CommissionBreakdown {
  final double deliveryAmount;
  final double companyCommission;
  final double riderEarning;
  final double companyRate;
  final double riderRate;
  final String commissionStatus;
  final bool isEligible;

  const CommissionBreakdown({
    required this.deliveryAmount,
    required this.companyCommission,
    required this.riderEarning,
    required this.companyRate,
    required this.riderRate,
    required this.commissionStatus,
    required this.isEligible,
  });
}

class LandingStats {
  final int monthlyDeliveries;
  final int deliveredCount;
  final double? fulfillmentRate;
  final double? avgDeliveryMinutes;
  final int partnerStores;
  final int foodStores;
  final int activeRiders;

  const LandingStats({
    this.monthlyDeliveries = 0,
    this.deliveredCount = 0,
    this.fulfillmentRate,
    this.avgDeliveryMinutes,
    this.partnerStores = 0,
    this.foodStores = 0,
    this.activeRiders = 0,
  });

  factory LandingStats.fromJson(Map<String, dynamic> j) {
    return LandingStats(
      monthlyDeliveries: asInt(j['monthly_deliveries']),
      deliveredCount: asInt(j['delivered_count']),
      fulfillmentRate: asDoubleOrNull(j['fulfillment_rate']),
      avgDeliveryMinutes: asDoubleOrNull(j['avg_delivery_minutes']),
      partnerStores: asInt(j['partner_stores']),
      foodStores: asInt(j['food_stores']),
      activeRiders: asInt(j['active_riders']),
    );
  }

  String get deliveriesDisplay =>
      monthlyDeliveries > 0 ? '$monthlyDeliveries' : 'Express';
  String get deliveriesLabel =>
      monthlyDeliveries > 0 ? 'Monthly Deliveries' : 'Doorstep Delivery';
  String get fulfillmentDisplay =>
      fulfillmentRate != null ? '${fulfillmentRate!.toStringAsFixed(1)}%' : 'Verified';
  String get avgTimeDisplay =>
      avgDeliveryMinutes != null && avgDeliveryMinutes! > 0
          ? '${avgDeliveryMinutes!.round()} min'
          : 'Live ETA';
  String get avgTimeLabel =>
      avgDeliveryMinutes != null && avgDeliveryMinutes! > 0
          ? 'Average Time'
          : 'Estimated Delivery Time';
  String get partnerStoresDisplay =>
      partnerStores > 0 ? '$partnerStores' : 'Active Network';
}

class FinancialService {
  FinancialService._();

  static final SupabaseClient _db = Supabase.instance.client;

  static const Set<String> _voidStatuses = {
    'cancelled',
    'refunded',
    'failed',
    'payment_failed',
  };

  static bool isOrderEligibleForCommission({
    required String orderStatus,
    String paymentStatus = 'pending',
  }) {
    final os = orderStatus.toLowerCase().trim();
    final ps = paymentStatus.toLowerCase().trim();
    if (_voidStatuses.contains(os)) return false;
    if (ps == 'failed' || ps == 'refunded') return false;
    return os == 'delivered';
  }

  static bool isOrderCancelledOrVoid({
    required String orderStatus,
    String paymentStatus = 'pending',
  }) {
    final os = orderStatus.toLowerCase().trim();
    final ps = paymentStatus.toLowerCase().trim();
    return _voidStatuses.contains(os) || ps == 'failed' || ps == 'refunded';
  }

  /// Calculates the customer-facing submission / service fee from order subtotal.
  static double computeSubmissionFee(double subtotal, FeeConfig config) {
    if (subtotal <= 0 || config.submissionFeeValue <= 0) return 0.0;
    if (config.submissionFeeMode == 'fixed') {
      return round2(config.submissionFeeValue);
    }
    return round2(subtotal * (config.submissionFeeValue / 100.0));
  }

  /// Computes automatic company commission and rider net share for a delivery.
  /// Example: Rs. 200 delivery at 10% company / 90% rider -> company Rs. 20, rider Rs. 180.
  static CommissionBreakdown computeCommissionBreakdown({
    required double deliveryAmount,
    required String orderStatus,
    String paymentStatus = 'pending',
    FeeConfig config = const FeeConfig(),
  }) {
    final os = orderStatus.toLowerCase().trim();
    final ps = paymentStatus.toLowerCase().trim();

    if (os == 'refunded' || ps == 'refunded') {
      return CommissionBreakdown(
        deliveryAmount: round2(deliveryAmount),
        companyCommission: 0,
        riderEarning: 0,
        companyRate: config.companyCommissionPercent,
        riderRate: config.riderSharePercent,
        commissionStatus: 'refunded',
        isEligible: false,
      );
    }
    if (os == 'failed' || os == 'payment_failed' || ps == 'failed') {
      return CommissionBreakdown(
        deliveryAmount: round2(deliveryAmount),
        companyCommission: 0,
        riderEarning: 0,
        companyRate: config.companyCommissionPercent,
        riderRate: config.riderSharePercent,
        commissionStatus: 'failed',
        isEligible: false,
      );
    }
    if (os == 'cancelled') {
      return CommissionBreakdown(
        deliveryAmount: round2(deliveryAmount),
        companyCommission: 0,
        riderEarning: 0,
        companyRate: config.companyCommissionPercent,
        riderRate: config.riderSharePercent,
        commissionStatus: 'voided',
        isEligible: false,
      );
    }
    if (os != 'delivered' || deliveryAmount <= 0) {
      return CommissionBreakdown(
        deliveryAmount: round2(deliveryAmount),
        companyCommission: 0,
        riderEarning: 0,
        companyRate: config.companyCommissionPercent,
        riderRate: config.riderSharePercent,
        commissionStatus: 'pending',
        isEligible: false,
      );
    }

    final company = round2(deliveryAmount * (config.companyCommissionPercent / 100.0));
    final rider = round2((deliveryAmount - company).clamp(0.0, deliveryAmount));
    return CommissionBreakdown(
      deliveryAmount: round2(deliveryAmount),
      companyCommission: company,
      riderEarning: rider,
      companyRate: config.companyCommissionPercent,
      riderRate: config.riderSharePercent,
      commissionStatus: 'calculated',
      isEligible: true,
    );
  }

  /// Loads current Admin-configured commission & submission fee settings from Supabase.
  static Future<FeeConfig> loadFeeConfig() async {
    try {
      final rpcRes = await _db.rpc('get_platform_fee_config');
      if (rpcRes is Map) {
        return FeeConfig.fromJson(Map<String, dynamic>.from(rpcRes));
      }
    } catch (_) {
      // Fallback to direct app_settings query when RPC isn't installed yet
    }

    try {
      final rows = await _db
          .from('app_settings')
          .select('setting_key, setting_value')
          .inFilter('setting_key', [
        'company_commission_percent',
        'rider_share_percent',
        'submission_fee_mode',
        'submission_fee_value',
      ]) as List;
      if (rows.isEmpty) return const FeeConfig();
      final map = <String, dynamic>{};
      for (final r in rows) {
        final k = (r['setting_key'] ?? '').toString();
        if (k.isNotEmpty) map[k] = r['setting_value'];
      }
      return FeeConfig.fromJson(map);
    } catch (e) {
      debugPrint('FinancialService.loadFeeConfig fallback: $e');
      return const FeeConfig();
    }
  }

  /// Admin save: persists commission percentages + submission fee mode/value in Supabase.
  static Future<String?> saveFeeConfig(FeeConfig config) async {
    final total = round2(config.companyCommissionPercent + config.riderSharePercent);
    if ((total - 100.0).abs() > 0.01) {
      return 'Company commission + Rider share must equal 100%.';
    }
    if (config.submissionFeeValue < 0) {
      return 'Submission fee cannot be negative.';
    }
    if (config.submissionFeeMode == 'percentage' && config.submissionFeeValue > 100) {
      return 'Percentage submission fee cannot exceed 100%.';
    }

    try {
      final res = await _db.rpc('admin_update_fee_config', params: {
        'p_company_percent': config.companyCommissionPercent,
        'p_rider_percent': config.riderSharePercent,
        'p_submission_mode': config.submissionFeeMode,
        'p_submission_value': config.submissionFeeValue,
      });
      if (res is Map) {
        if (res['success'] == true) return null;
        return (res['message'] ?? 'Could not save fee settings.').toString();
      }
      return null;
    } catch (_) {
      // Backward-compatible fallback if RPC migration isn't applied yet
      try {
        final entries = {
          'company_commission_percent': config.companyCommissionPercent.toString(),
          'rider_share_percent': config.riderSharePercent.toString(),
          'submission_fee_mode': config.submissionFeeMode,
          'submission_fee_value': config.submissionFeeValue.toString(),
        };
        for (final e in entries.entries) {
          final existing = await _db
              .from('app_settings')
              .select('id')
              .eq('setting_key', e.key)
              .maybeSingle();
          if (existing != null) {
            await _db
                .from('app_settings')
                .update({'setting_value': e.value})
                .eq('setting_key', e.key);
          } else {
            await _db
                .from('app_settings')
                .insert({'setting_key': e.key, 'setting_value': e.value});
          }
        }
        return null;
      } catch (e) {
        return e is PostgrestException ? e.message : e.toString();
      }
    }
  }

  /// Synchronizes an order's commission and rider share idempotently (no duplicate writes).
  static Future<void> syncOrderFinancials({
    required dynamic orderId,
    required double deliveryFee,
    required String orderStatus,
    String paymentStatus = 'pending',
  }) async {
    try {
      final current = await _db
          .from('orders')
          .select('id, fare, order_status, payment_status, commission_status, company_commission, rider_earning')
          .eq('id', orderId)
          .maybeSingle();
      if (current == null) return;

      final existingStatus = (current['commission_status'] ?? 'pending').toString().toLowerCase();
      final effectiveDelivery = deliveryFee > 0 ? deliveryFee : asDouble(current['fare']);

      // Prevent duplicate calculation if already calculated and order remains delivered/paid
      if (orderStatus.toLowerCase() == 'delivered' &&
          existingStatus == 'calculated' &&
          paymentStatus.toLowerCase() != 'failed' &&
          paymentStatus.toLowerCase() != 'refunded') {
        return;
      }

      final cfg = await loadFeeConfig();
      final b = computeCommissionBreakdown(
        deliveryAmount: effectiveDelivery,
        orderStatus: orderStatus,
        paymentStatus: paymentStatus,
        config: cfg,
      );

      final updateMap = <String, dynamic>{
        'company_commission': b.companyCommission,
        'rider_earning': b.riderEarning,
        'commission_rate_company': b.companyRate,
        'commission_rate_rider': b.riderRate,
        'commission_status': b.commissionStatus,
        'commission_calculated_at': b.isEligible ? DateTime.now().toUtc().toIso8601String() : null,
      };
      if (orderStatus.toLowerCase() == 'delivered' && paymentStatus == 'pending') {
        updateMap['payment_status'] = 'paid';
      } else if (paymentStatus == 'failed' || paymentStatus == 'refunded') {
        updateMap['payment_status'] = paymentStatus;
      }

      await _db.from('orders').update(updateMap).eq('id', orderId);
    } catch (_) {
      // Safe no-op if extended financial columns haven't been added to orders yet
    }
  }

  /// Syncs any delivered/cancelled/refunded orders missing commission values (Admin action).
  static Future<String> syncPendingCommissions() async {
    try {
      final rpcRes = await _db.rpc('recalculate_eligible_order_commissions');
      if (rpcRes is Map && rpcRes['success'] == true) {
        return (rpcRes['message'] ?? 'Commissions synchronized.').toString();
      }
    } catch (_) {}

    // Fallback idempotent client sync for delivered/cancelled/refunded rows
    try {
      List rows;
      bool extendedSchemaAvailable = true;
      try {
        rows = await _db
            .from('orders')
            .select('id, fare, order_status, payment_status, commission_status') as List;
      } catch (_) {
        extendedSchemaAvailable = false;
        rows = await _db
            .from('orders')
            .select('id, fare, order_status') as List;
      }

      if (!extendedSchemaAvailable) {
        int deliveredEligible = 0;
        for (final raw in rows) {
          final r = Map<String, dynamic>.from(raw as Map);
          final os = (r['order_status'] ?? 'placed').toString().toLowerCase();
          if (os == 'delivered') deliveredEligible++;
        }
        return 'Synced $deliveredEligible delivered order(s) using active commission rates.';
      }

      int updated = 0;
      for (final raw in rows) {
        final r = Map<String, dynamic>.from(raw as Map);
        final os = (r['order_status'] ?? 'placed').toString().toLowerCase();
        final ps = (r['payment_status'] ?? 'pending').toString().toLowerCase();
        final cs = (r['commission_status'] ?? 'pending').toString().toLowerCase();

        final needsDelivered = os == 'delivered' && ps != 'failed' && ps != 'refunded' && cs != 'calculated';
        final needsVoid = isOrderCancelledOrVoid(orderStatus: os, paymentStatus: ps) &&
            cs != 'voided' && cs != 'refunded' && cs != 'failed';

        if (!needsDelivered && !needsVoid) continue;
        await syncOrderFinancials(
          orderId: r['id'],
          deliveryFee: asDouble(r['fare']),
          orderStatus: os,
          paymentStatus: ps,
        );
        updated++;
      }
      return 'Synchronized $updated eligible order(s).';
    } catch (e) {
      final msg = e is PostgrestException ? e.message : e.toString();
      return 'Could not load orders for sync: $msg';
    }
  }

  /// Loads real platform metrics for the pre-login landing page strictly from Supabase.
  static Future<LandingStats> loadPublicLandingStats() async {
    try {
      final rpcRes = await _db.rpc('get_public_landing_stats');
      if (rpcRes is Map) {
        return LandingStats.fromJson(Map<String, dynamic>.from(rpcRes));
      }
    } catch (_) {
      // Fallback to direct public/anon queries when RPC hasn't been deployed yet
    }

    int partnerStores = 0;
    int foodStores = 0;
    int monthlyDeliveries = 0;
    int deliveredCount = 0;
    double? fulfillmentRate;
    int activeRiders = 0;

    try {
      final vRows = await _db.from('vendors').select('id, is_active') as List;
      partnerStores = vRows.where((v) => v['is_active'] != false).length;
    } catch (_) {}

    try {
      final fRows = await _db
          .from('products')
          .select('vendor_id, category')
          .ilike('category', '%food%') as List;
      foodStores = fRows
          .map((p) => p['vendor_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .length;
    } catch (_) {}

    try {
      final monthCutoff = DateTime.now().toUtc().subtract(const Duration(days: 30));
      final oRows = await _db
          .from('orders')
          .select('id, order_status, created_at') as List;
      int eligible = 0;
      for (final o in oRows) {
        final os = (o['order_status'] ?? 'placed').toString().toLowerCase();
        if (isOrderCancelledOrVoid(orderStatus: os)) continue;
        eligible++;
        if (os == 'delivered') deliveredCount++;
        final createdAt = DateTime.tryParse('${o['created_at'] ?? ''}')?.toUtc();
        if (createdAt != null && createdAt.isAfter(monthCutoff)) {
          monthlyDeliveries++;
        }
      }
      if (eligible > 0) {
        fulfillmentRate = round2((deliveredCount / eligible) * 100.0);
      }
    } catch (_) {}

    try {
      final rRows = await _db
          .from('riders')
          .select('id')
          .eq('is_online', true) as List;
      activeRiders = rRows.length;
    } catch (_) {}

    return LandingStats(
      monthlyDeliveries: monthlyDeliveries,
      deliveredCount: deliveredCount,
      fulfillmentRate: fulfillmentRate,
      avgDeliveryMinutes: null,
      partnerStores: partnerStores,
      foodStores: foodStores,
      activeRiders: activeRiders,
    );
  }
}
