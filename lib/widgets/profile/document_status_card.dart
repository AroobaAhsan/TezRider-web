import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../services/verification_service.dart';
import '../../theme/app_theme.dart';

class DocumentStatusCard extends StatelessWidget {
  final VerificationInfo info;
  const DocumentStatusCard({super.key, required this.info});

  static (String, Color, IconData) styleFor(String status) => switch (status) {
        'approved' || 'verified' => ('Verified', AppColors.success, Icons.verified_rounded),
        'pending' => ('Pending review', const Color(0xFFD97706), Icons.hourglass_top_rounded),
        'rejected' => ('Rejected', AppColors.error, Icons.cancel_rounded),
        'expired' => ('Expired', const Color(0xFFEA580C), Icons.event_busy_rounded),
        _ => ('Not submitted', AppColors.textSecondary, Icons.radio_button_unchecked_rounded),
      };

  Widget _row(String label, String status, {String? note, Color? noteColor}) {
    final (text, color, icon) = styleFor(status);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            if (note != null)
              Text(note, style: TextStyle(fontSize: 12, color: noteColor ?? AppColors.textSecondary)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
          child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Document verification'.tr, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 4),
        for (final d in info.documents)
          _row(
            d.label,
            d.status,
            note: d.status == 'rejected' && (d.rejectionReason ?? '').isNotEmpty
                ? 'Reason: ${d.rejectionReason}'
                : (d.expiresOn == null
                    ? (d.replacementRequested ? 'Replacement requested — waiting for Admin' : null)
                    : _expiryNote(d, today)),
            noteColor: d.status == 'rejected' ? AppColors.error : null,
          ),
        _row('Payout account', info.payoutStatus,
            note: info.payoutStatus == 'missing' ? 'Add it in Profile → Payout account' : null),
      ]),
    );
  }

  static String _expiryNote(VerificationDocument d, DateTime today) {
    final left = d.daysLeft(today)!;
    final date = DateFormat('dd MMM yyyy').format(d.expiresOn!);
    if (left < 0) return 'Expired on $date — upload the renewed document';
    if (left <= 30) return 'Expires on $date ($left days left)';
    return 'Valid until $date';
  }
}
