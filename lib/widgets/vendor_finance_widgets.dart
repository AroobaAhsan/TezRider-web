import 'package:flutter/material.dart';
import '../services/vendor_finance_service.dart';
import '../theme/app_theme.dart';
import 'engaging_ui.dart';

/// Shared by Admin > Finance and the vendor Payment & Earnings screen.

/// Rs. 12,345.50 (no decimals when whole).
String fmtRs(double v) {
  final neg = v < 0;
  final totalCents = (v.abs() * 100).round();
  final whole = totalCents ~/ 100;
  final cents = totalCents % 100;
  final s = whole.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  final dec = cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}';
  return '${neg && totalCents > 0 ? '-' : ''}Rs. $b$dec';
}

String fmtPct(double v) =>
    '${v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2)}%';

Color payoutStatusColor(String s) {
  switch (s) {
    case 'completed':
      return AppColors.success;
    case 'processing':
      return AppColors.info;
    case 'pending':
      return AppColors.warning;
    default:
      return AppColors.error;
  }
}

String settlementLabel(String s) {
  switch (s) {
    case 'paid':
      return 'Paid';
    case 'in_process':
      return 'Payout in process';
    case 'reversed':
      return 'Reversed';
    case 'reversed_after_paid':
      return 'Reversed after payout';
    default:
      return 'Pending payout';
  }
}

Color settlementColor(String s) {
  switch (s) {
    case 'paid':
      return AppColors.success;
    case 'in_process':
      return AppColors.info;
    case 'reversed':
    case 'reversed_after_paid':
      return AppColors.error;
    default:
      return AppColors.warning;
  }
}

String financeDate(DateTime? d) {
  if (d == null) return '—';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h12 = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
  return '${d.day} ${months[d.month - 1]} ${d.year} · $h12:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
}

/// One order's commission breakdown (shared by the admin sheet and vendor screen).
class LedgerEntryTile extends StatelessWidget {
  final VendorLedgerEntry entry;
  const LedgerEntryTile({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final st = e.settlement;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Order #${e.orderId}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      decoration: e.isReversed ? TextDecoration.lineThrough : null,
                    )),
              ),
              StatusPillBadge(label: settlementLabel(st), color: settlementColor(st)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Sale ${fmtRs(e.gross)} − ${fmtPct(e.rate)} commission ${fmtRs(e.commission)} = ${fmtRs(e.net)}',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          Text(
            [
              financeDate(e.earnedAt),
              if (e.rateSource == 'vendor_override') 'custom rate',
              if (e.payoutId != null) 'payout #${e.payoutId}',
              if (e.isReversed && (e.reversalReason ?? '').isNotEmpty) e.reversalReason!.replaceAll('_', ' '),
            ].join(' · '),
            style: const TextStyle(fontSize: 10.5, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }
}

