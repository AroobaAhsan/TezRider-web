import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../theme/app_theme.dart';
import '../controllers/admin_ops_controller.dart';
import '../models/admin_models.dart';
import '../widgets/admin_common.dart';

/// Account details + block / suspend / reactivate + status history.
/// Works for customers, riders and vendors.
class AdminUserSheet extends StatefulWidget {
  final String userId;
  const AdminUserSheet({super.key, required this.userId});

  static Future<void> show(String userId) => Get.bottomSheet(
        AdminUserSheet(userId: userId),
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
      );

  @override
  State<AdminUserSheet> createState() => _AdminUserSheetState();
}

class _AdminUserSheetState extends State<AdminUserSheet> {
  final ops = Get.find<AdminOpsController>();
  late Future<List<AuditEntry>> _hist;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _hist = ops.repo.history('user', widget.userId);
  }

  Future<void> _change(String status, String title, String msg, String label, Color color) async {
    final reason = await askReason(title: title, message: msg, confirmLabel: label, color: color);
    if (reason == null) return;
    setState(() => _busy = true);
    final err = await ops.setUserStatus(widget.userId, status, reason);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _hist = ops.repo.history('user', widget.userId);
    });
    err == null ? adminSnack('Account is now $status') : adminSnack(err, error: true);
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final u = ops.userById(widget.userId);
      if (u == null) return const AdminSheet(children: [Text('User not found')]);
      final st = u.accountStatus;
      final isAdmin = u.role == 'admin';
      final cfg = ops.feeConfig.value;

      // Customer stats
      final custOrders = ops.orders.where((o) => o.userId == u.id).toList();
      final custCompleted = custOrders.where((o) => o.isDeliveredEligible).length;
      final custPending = custOrders.where((o) => o.isLive).length;
      final custCancelled = custOrders.where((o) => o.isVoidOrInactive).length;
      final custSpent = custOrders.where((o) => !o.isVoidOrInactive).fold<double>(0, (a, o) => a + o.amount);
      final custSubFees = custOrders.where((o) => !o.isVoidOrInactive).fold<double>(0, (a, o) => a + o.submissionFee);

      // Rider stats
      final riderOrders = ops.orders.where((o) => o.riderId == u.id).toList();
      final riderCompleted = riderOrders.where((o) => o.isDeliveredEligible).toList();
      final riderPending = riderOrders.where((o) => o.isLive).length;
      final riderCancelled = riderOrders.where((o) => o.isVoidOrInactive).length;
      final riderGrossFares = riderCompleted.fold<double>(0, (a, o) => a + o.fare);
      final riderCommission = riderCompleted.fold<double>(0, (a, o) => a + o.resolvedCommission(cfg).companyCommission);
      final riderNetEarnings = riderCompleted.fold<double>(0, (a, o) => a + o.resolvedCommission(cfg).riderEarning);

      // Vendor stats (from vendor_orders joined by vendor_id)
      final vOrders = ops.vendorOrders.where((vo) => vo['vendor_id']?.toString() == u.id).toList();
      final vCompleted = vOrders.where((vo) => vo['status'] == 'delivered').length;
      final vPending = vOrders.where((vo) {
        final s = (vo['status'] ?? '').toString();
        return s != 'delivered' && s != 'cancelled' && s != 'prescription_rejected';
      }).length;
      final vCancelled = vOrders.where((vo) {
        final s = (vo['status'] ?? '').toString();
        return s == 'cancelled' || s == 'prescription_rejected';
      }).length;
      final vSales = vOrders
          .where((vo) => vo['status'] == 'delivered')
          .fold<double>(0, (a, vo) => a + ((vo['sub_total'] is num) ? (vo['sub_total'] as num).toDouble() : double.tryParse('${vo['sub_total'] ?? ''}') ?? 0));

      return AdminSheet(children: [
        Row(children: [
          Expanded(child: Text(u.name.isEmpty ? 'Unnamed' : u.name,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
          adminPill(st, accountStatusColor(st)),
        ]),
        Text(u.role.toUpperCase(), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        const SizedBox(height: 12),
        adminInfoRow('Email', u.email),
        adminInfoRow('Phone', u.phone ?? ''),
        adminInfoRow('Approval', u.verificationStatus),
        if (u.role == 'customer') ...[
          adminInfoRow('Orders', custOrders.isEmpty ? 'No Data Available (0)' : '${custOrders.length} total ($custCompleted done · $custPending active · $custCancelled void)'),
          adminInfoRow('Total spent', 'Rs. ${custSpent.toStringAsFixed(0)}'),
          adminInfoRow('Submission fees', 'Rs. ${custSubFees.toStringAsFixed(2)}'),
        ],
        if (u.role == 'rider') ...[
          adminInfoRow('Deliveries', riderOrders.isEmpty ? 'No Data Available (0)' : '${riderOrders.length} total (${riderCompleted.length} completed · $riderPending pending · $riderCancelled cancelled)'),
          adminInfoRow('Delivery fares', 'Rs. ${riderGrossFares.toStringAsFixed(2)}'),
          adminInfoRow('Company commission', 'Rs. ${riderCommission.toStringAsFixed(2)}'),
          adminInfoRow('Rider net earnings', 'Rs. ${riderNetEarnings.toStringAsFixed(2)}'),
        ],
        if (u.role == 'vendor') ...[
          adminInfoRow('Vendor orders', vOrders.isEmpty ? 'No Data Available (0)' : '${vOrders.length} total ($vCompleted completed · $vPending pending · $vCancelled cancelled)'),
          adminInfoRow('Completed sales', 'Rs. ${vSales.toStringAsFixed(2)}'),
        ],
        if (st != 'active' && (u.statusReason ?? '').isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: accountStatusColor(st).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
            child: Text('Reason: ${u.statusReason}', style: const TextStyle(fontSize: 12)),
          ),
        const SizedBox(height: 18),
        if (isAdmin)
          const Text('Admin accounts cannot be restricted.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12))
        else if (_busy)
          const Center(child: CircularProgressIndicator(strokeWidth: 2))
        else
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (st != 'suspended')
              adminActionButton('Suspend', AppColors.warning, () => _change('suspended', 'Suspend account',
                  'The user will be signed out and cannot log in until reactivated.', 'Suspend', AppColors.warning),
                  icon: Icons.pause_circle_rounded),
            if (st != 'blocked')
              adminActionButton('Block', AppColors.error, () => _change('blocked', 'Block account',
                  'The user will be signed out and cannot log in.', 'Block', AppColors.error),
                  icon: Icons.block_rounded),
            if (st != 'active')
              adminActionButton('Reactivate', AppColors.success, () => _change('active', 'Reactivate account',
                  'The user will be able to log in again.', 'Reactivate', AppColors.success),
                  icon: Icons.check_circle_rounded),
          ]),
        const SizedBox(height: 22),
        const Text('Status history', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        const SizedBox(height: 10),
        FutureBuilder<List<AuditEntry>>(
          future: _hist,
          builder: (_, s) => s.connectionState != ConnectionState.done
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : adminHistoryList(s.data ?? []),
        ),
      ]);
    });
  }
}
