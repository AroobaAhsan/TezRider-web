import 'package:supabase_flutter/supabase_flutter.dart';

/// Blocks suspended / blocked accounts from using the portal.
class AccountGuard {
  static bool isRestricted(Map? rec) {
    final s = (rec?['account_status'] ?? 'active').toString();
    return s == 'suspended' || s == 'blocked';
  }

  static String message(Map? rec) {
    final s = (rec?['account_status'] ?? '').toString();
    final r = (rec?['status_reason'] ?? '').toString();
    final head = s == 'blocked'
        ? 'Your account has been blocked.'
        : 'Your account is suspended.';
    return r.isEmpty ? '$head Contact support.' : '$head Reason: $r';
  }

  static Future<void> signOutRestricted() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
  }
}
