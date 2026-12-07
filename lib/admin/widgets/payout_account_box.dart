import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/payout_account_service.dart';
import '../../theme/app_theme.dart';
import 'admin_common.dart';

class PayoutAccountBox extends StatelessWidget {
  final PayoutAccount? account;
  final VoidCallback? onVerify;
  final VoidCallback? onReject;
  final bool compact;

  const PayoutAccountBox({
    super.key,
    required this.account,
    this.onVerify,
    this.onReject,
    this.compact = false,
  });

  static Color statusColor(String s) => switch (s) {
        'verified' => AppColors.success,
        'rejected' => AppColors.error,
        _ => AppColors.warning,
      };

  static IconData methodIcon(String m) => switch (m) {
        'bank' => Icons.account_balance_rounded,
        _ => Icons.phone_android_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final a = account;
    if (a == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: AppColors.error),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'No payout account added yet (JazzCash / Easypaisa / bank).',
                style: TextStyle(fontSize: 12, color: AppColors.error, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }

    final color = statusColor(a.status);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.bgSection,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(methodIcon(a.method), size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(a.methodLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    SelectableText(
                      a.number,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, letterSpacing: 0.3),
                    ),
                    Text('· ${a.title}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy number',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded, size: 16, color: AppColors.textSecondary),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: a.number));
                  adminSnack('Number copied.');
                },
              ),
              adminPill(a.status.toUpperCase(), color),
            ],
          ),
          if (a.isRejected && (a.rejectionReason ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Rejected: ${a.rejectionReason}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.error)),
            ),
          if (!compact && (onVerify != null || onReject != null) && !a.isVerified) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onVerify != null)
                  adminActionButton('Verify account', AppColors.success, onVerify!, icon: Icons.verified_rounded),
                if (onReject != null && !a.isRejected)
                  adminActionButton('Reject', AppColors.error, onReject!, icon: Icons.close_rounded),
              ],
            ),
          ],
          if (!compact && a.isVerified && onReject != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onReject,
                child: const Text('Mark as wrong / reject', style: TextStyle(fontSize: 11.5, color: AppColors.error)),
              ),
            ),
        ],
      ),
    );
  }
}
