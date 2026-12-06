import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps a finance screen in sync with whatever the admin changes, on the web
/// portal and in the mobile app alike (both use the same Supabase project).
///
/// Listens to realtime changes on the commission / payout tables and calls
/// [onChange] (debounced). A periodic refresh is the fallback for projects
/// where realtime is not enabled on these tables.
class VendorFinanceLive {
  VendorFinanceLive({
    required this.onChange,
    this.vendorUserId,
    this.pollEvery = const Duration(seconds: 45),
    this.tables = vendorTables,
  });

  /// Rider finance: payouts, COD cash, orders (rider_id) and fee settings.
  factory VendorFinanceLive.rider({
    required Future<void> Function() onChange,
    String? riderUserId,
  }) =>
      VendorFinanceLive(onChange: onChange, vendorUserId: riderUserId, tables: riderTables);

  /// Called after something changed. Should reload the finance figures.
  final Future<void> Function() onChange;

  /// Limits ledger / payout events to one vendor (null = all, for admin).
  final String? vendorUserId;
  final Duration pollEvery;

  RealtimeChannel? _channel;
  Timer? _debounce;
  Timer? _poll;
  bool _running = false;

  /// table -> column holding the user id (null = not filtered).
  final Map<String, String?> tables;

  static const Map<String, String?> vendorTables = {
    'vendor_payouts': 'vendor_user_id',
    'vendor_commission_ledger': 'vendor_user_id',
    'vendor_commission_overrides': 'vendor_user_id',
    'app_settings': null,
  };

  static const Map<String, String?> riderTables = {
    'rider_payouts': 'rider_user_id',
    'rider_cod_settlements': 'rider_user_id',
    'orders': 'rider_id',
    'app_settings': null,
  };

  void start() {
    stop();
    final db = Supabase.instance.client;
    final vid = int.tryParse(vendorUserId ?? '');
    try {
      var ch = db.channel('finance_live_${tables.keys.first}_${vid ?? 'all'}_${DateTime.now().microsecondsSinceEpoch}');
      for (final entry in tables.entries) {
        final t = entry.key;
        final col = entry.value;
        final perVendor = vid != null && col != null;
        ch = ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: t,
          filter: perVendor
              ? PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: col,
                  value: vid,
                )
              : null,
          callback: (_) => _schedule(),
        );
      }
      _channel = ch.subscribe();
    } catch (e) {
      debugPrint('VendorFinanceLive realtime unavailable: $e');
    }
    _poll = Timer.periodic(pollEvery, (_) => _schedule());
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () async {
      if (_running) return;
      _running = true;
      try {
        await onChange();
      } catch (e) {
        debugPrint('VendorFinanceLive refresh failed: $e');
      } finally {
        _running = false;
      }
    });
  }

  void stop() {
    _debounce?.cancel();
    _poll?.cancel();
    _debounce = null;
    _poll = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        Supabase.instance.client.removeChannel(ch);
      } catch (_) {}
    }
  }
}
