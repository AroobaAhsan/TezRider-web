import 'package:flutter/material.dart';
import '../controllers/auth_controller.dart';
import '../services/user_lookup.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';

/// Route guard that checks the signed-in account's REAL role in the database.
/// (AuthMiddleware only checks that somebody is logged in, so typing
/// /#/admin_home with a vendor session used to open the admin panel.)
class RoleGate extends StatefulWidget {
  final String role; // 'admin' | 'vendor'
  final Widget child;
  const RoleGate({super.key, required this.role, required this.child});

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  late final Future<String?> _check = _verify();

  /// Returns null when allowed, otherwise the reason to show.
  Future<String?> _verify() async {
    final db = Supabase.instance.client;
    final email = db.auth.currentUser?.email;
    if (email == null) return 'Please sign in.';
    try {
      final rec = await UserLookup.byEmail(email, columns: 'role, verification_status, account_status');
      if (rec == null) return 'No profile found for this account.';
      final acct = (rec['account_status'] ?? 'active').toString();
      if (acct == 'suspended' || acct == 'blocked') return 'This account is $acct.';
      if ((rec['role'] ?? '').toString() != widget.role) {
        return 'This page is only for ${widget.role} accounts.';
      }
      if (widget.role == 'vendor' &&
          (rec['verification_status'] ?? 'pending').toString() != 'approved') {
        return 'Your vendor account is not approved yet.';
      }
      return null;
    } catch (e) {
      return 'Could not verify your account: $e';
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _check,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: AppColors.bgLight,
            body: Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2)),
          );
        }
        final denied = snap.data;
        if (denied == null) return widget.child;
        return Scaffold(
          backgroundColor: AppColors.bgLight,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_outline_rounded, size: 48, color: AppColors.error),
                const SizedBox(height: 12),
                Text(denied, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => Get.find<AuthController>().logout(),
                  child: const Text('Back to sign in'),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}