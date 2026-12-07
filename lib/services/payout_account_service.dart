import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/value_parsing.dart';

class PayoutAccount {
  final String userId;
  final String method;
  final String title;
  final String number;
  final String bankName;
  final String status;
  final String? rejectionReason;
  final DateTime? updatedAt;

  const PayoutAccount({
    required this.userId,
    required this.method,
    required this.title,
    required this.number,
    this.bankName = '',
    this.status = 'pending',
    this.rejectionReason,
    this.updatedAt,
  });

  factory PayoutAccount.fromJson(Map j, String idColumn) => PayoutAccount(
        userId: '${j[idColumn]}',
        method: (j['method'] ?? '').toString().toLowerCase(),
        title: (j['account_title'] ?? '').toString(),
        number: (j['account_number'] ?? '').toString(),
        bankName: (j['bank_name'] ?? '').toString(),
        status: (j['verification_status'] ?? 'pending').toString().toLowerCase(),
        rejectionReason: j['rejection_reason']?.toString(),
        updatedAt: asLocalDateTime(j['updated_at']),
      );

  String get methodLabel => switch (method) {
        'jazzcash' => 'JazzCash',
        'easypaisa' => 'Easypaisa',
        'bank' => bankName.isNotEmpty ? 'Bank · $bankName' : 'Bank',
        _ => method,
      };

  String get payoutMethodOption => switch (method) {
        'jazzcash' => 'JazzCash',
        'easypaisa' => 'Easypaisa',
        'bank' => 'Bank transfer',
        _ => 'Other',
      };

  bool get isVerified => status == 'verified';
  bool get isRejected => status == 'rejected';
}

class PayoutAccountService {
  PayoutAccountService._();
  static SupabaseClient get _db => Supabase.instance.client;

  static Future<Map<String, PayoutAccount>> loadAll({required bool vendors}) async {
    final table = vendors ? 'vendor_payout_accounts' : 'rider_payout_accounts';
    final idCol = vendors ? 'vendor_user_id' : 'rider_user_id';
    try {
      final rows = await _db.from(table).select() as List;
      return {
        for (final r in rows)
          '${(r as Map)[idCol]}': PayoutAccount.fromJson(r, idCol),
      };
    } catch (e) {
      debugPrint('PayoutAccountService.loadAll($table): $e');
      return const {};
    }
  }

  static Future<(bool, String)> review(String userId, {required bool approve, String? reason}) async {
    try {
      final res = await _db.rpc('admin_review_payout_account', params: {
        'p_user_id': int.parse(userId),
        'p_approve': approve,
        'p_reason': reason,
      });
      if (res is Map) return (res['success'] == true, (res['message'] ?? '').toString());
      return (false, 'Unexpected response from the server.');
    } catch (e) {
      return (false, e is PostgrestException ? e.message : e.toString());
    }
  }
}
