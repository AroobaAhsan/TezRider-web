import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../controllers/admin_ops_controller.dart';
import '../models/admin_models.dart';
import '../widgets/admin_common.dart';
import '../widgets/delivery_proof_section.dart';

class AdminOrdersTab extends StatefulWidget {
  const AdminOrdersTab({super.key});
  @override
  State<AdminOrdersTab> createState() => _AdminOrdersTabState();
}

class _AdminOrdersTabState extends State<AdminOrdersTab> {
  final ops = Get.find<AdminOpsController>();
  String get _filter => ops.ordersFilter.value;
  String _q = '';

  bool _match(AdminOrder o) {
    if (_filter == 'live' && !o.isLive) return false;
    if (_filter == 'delivered' && o.status != 'delivered') return false;
    if (_filter == 'cancelled' && o.status != 'cancelled') return false;
    if (_filter == 'voided' && !o.isVoidOrInactive) return false;
    if (_q.isEmpty) return true;
    final cust = ops.userById(o.userId)?.name.toLowerCase() ?? '';
    return o.id.contains(_q) || cust.contains(_q) || (o.address ?? '').toLowerCase().contains(_q);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Obx(() => PortalSectionHeader(
                title: 'Orders Directory',
                subtitle: '${ops.orders.length} total orders · ${ops.orders.where((o) => o.isLive).length} live',
                icon: Icons.shopping_bag_rounded,
                color: AppColors.primary,
              )),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: const InputDecoration(
                hintText: 'Search order #, customer or address', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Obx(() => adminFilterChips<String>(
            values: const ['live', 'all', 'delivered', 'cancelled', 'voided'], selected: ops.ordersFilter.value,
            label: (v) => v[0].toUpperCase() + v.substring(1),
            onTap: (v) => ops.ordersFilter.value = v,
          )),
        ),
        const SizedBox(height: 10),
        Expanded(child: Obx(() {
          final list = ops.orders.where(_match).toList();
          if (list.isEmpty) {
            return Center(child: Text(ops.error.value ?? 'No orders found.',
                style: const TextStyle(color: AppColors.textSecondary)));
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final o = list[i];
              final stColor = orderStatusColor(o.status);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PortalSurfaceCard(
                  onTap: () => AdminOrderSheet.show(o.id),
                  padding: const EdgeInsets.all(16),
                  radius: 18,
                  child: Row(children: [
                    EngagingIconBadge(
                      icon: o.status == 'delivered'
                          ? Icons.verified_rounded
                          : (o.status == 'cancelled' ? Icons.cancel_rounded : Icons.local_shipping_rounded),
                      color: stColor,
                      size: 42,
                      iconSize: 20,
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Order #${o.id}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                      Text(ops.userById(o.userId)?.name ?? 'Customer ${o.userId}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      Text('Rs. ${o.amount.toStringAsFixed(0)} · ${o.paymentMethod} · ${adminDate(o.createdAt)}',
                          style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                    ])),
                    adminPill(o.status.replaceAll('_', ' '), stColor),
                  ]),
                ),
              );
            },
          );
        })),
      ]),
    );
  }
}

class AdminOrderSheet extends StatefulWidget {
  final String orderId;
  const AdminOrderSheet({super.key, required this.orderId});

  static Future<void> show(String orderId) => Get.bottomSheet(
        AdminOrderSheet(orderId: orderId),
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
      );

  @override
  State<AdminOrderSheet> createState() => _AdminOrderSheetState();
}

class _AdminOrderSheetState extends State<AdminOrderSheet> {
  final ops = Get.find<AdminOpsController>();
  late Future<List<AuditEntry>> _hist;
  late Future<List<Map<String, dynamic>>> _items;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _hist = ops.repo.history('order', widget.orderId);
    _items = ops.repo.orderItems(widget.orderId);
  }

  Future<void> _after(String? err, String ok) async {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _hist = ops.repo.history('order', widget.orderId);
    });
    err == null ? adminSnack(ok) : adminSnack(err, error: true);
  }

  Future<void> _cancel() async {
    final reason = await askReason(
        title: 'Cancel order #${widget.orderId}',
        message: 'The customer, vendor and rider will see this order as cancelled.',
        confirmLabel: 'Cancel order', color: AppColors.error);
    if (reason == null) return;
    setState(() => _busy = true);
    _after(await ops.cancelOrder(widget.orderId, reason), 'Order cancelled');
  }

  Future<void> _reassign() async {
    final o = ops.orderById(widget.orderId);
    final riders = ops.activeRiders.where((r) => r.id != o?.riderId).toList();
    if (riders.isEmpty) {
      adminSnack('No other approved, active riders available.', error: true);
      return;
    }
    final picked = await Get.dialog<String>(SimpleDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Choose rider', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      children: riders.map((r) => SimpleDialogOption(
            onPressed: () => Get.back(result: r.id),
            child: Text('${r.name}  ·  ${r.phone ?? r.email}'),
          )).toList(),
    ));
    if (picked == null) return;
    final reason = await askReason(
        title: 'Reassign order #${widget.orderId}',
        message: 'The previous rider is released from this order.',
        confirmLabel: 'Reassign');
    if (reason == null) return;
    setState(() => _busy = true);
    _after(await ops.reassignOrder(widget.orderId, picked, reason), 'Rider reassigned');
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final o = ops.orderById(widget.orderId);
      if (o == null) return const AdminSheet(children: [Text('Order not found')]);
      final cust = ops.userById(o.userId);
      final rider = ops.userById(o.riderId);
      final vendor = ops.userById(o.vendorId);
      final comm = o.resolvedCommission(ops.feeConfig.value);
      return AdminSheet(children: [
        Row(children: [
          Expanded(child: Text('Order #${o.id}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
          adminPill(o.status.replaceAll('_', ' '), orderStatusColor(o.status)),
        ]),
        const SizedBox(height: 12),
        adminInfoRow('Customer', cust == null ? o.userId : '${cust.name} (${cust.phone ?? cust.email})'),
        adminInfoRow('Vendor', vendor?.name ?? o.vendorId ?? ''),
        adminInfoRow('Rider', rider == null ? (o.riderId ?? 'Not assigned') : '${rider.name} (${rider.phone ?? rider.email})'),
        adminInfoRow('Order Total', 'Rs. ${o.amount.toStringAsFixed(2)}'),
        if (o.subtotalAmount > 0)
          adminInfoRow('Items Subtotal', 'Rs. ${o.subtotalAmount.toStringAsFixed(2)}'),
        adminInfoRow('Delivery Fare', 'Rs. ${o.fare.toStringAsFixed(2)}'),
        adminInfoRow('Submission Fee', o.submissionFee > 0 ? 'Rs. ${o.submissionFee.toStringAsFixed(2)} (${o.submissionFeeType})' : 'Rs. 0'),
        if (o.couponDiscount > 0)
          adminInfoRow('Coupon Discount', '- Rs. ${o.couponDiscount.toStringAsFixed(2)}'),
        adminInfoRow('Payment', '${o.paymentMethod} (${o.paymentStatus})'),
        adminInfoRow('Company Commission (${comm.companyRate.toStringAsFixed(0)}%)', 'Rs. ${comm.companyCommission.toStringAsFixed(2)}'),
        adminInfoRow('Rider Net Share (${comm.riderRate.toStringAsFixed(0)}%)', 'Rs. ${comm.riderEarning.toStringAsFixed(2)}'),
        adminInfoRow('Commission Status', comm.commissionStatus.toUpperCase()),
        adminInfoRow('Address', o.address ?? ''),
        adminInfoRow('Placed', adminDate(o.createdAt)),
        if (o.status == 'cancelled') adminInfoRow('Cancel reason', o.cancelReason ?? ''),
        const SizedBox(height: 12),
        DeliveryProofSection(key: ValueKey('${o.id}-${o.status}'), orderId: o.id, status: o.status),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _items,
          builder: (_, s) {
            final items = s.data ?? [];
            if (items.isEmpty) return const SizedBox.shrink();
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Items', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 6),
              ...items.map((e) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('${e['qty']} × ${e['name']}  —  Rs. ${e['price']}',
                        style: const TextStyle(fontSize: 12)),
                  )),
              const SizedBox(height: 12),
            ]);
          },
        ),
        if (o.isLive) ...[
          if (_busy)
            const Center(child: CircularProgressIndicator(strokeWidth: 2))
          else
            Wrap(spacing: 10, runSpacing: 10, children: [
              adminActionButton('Reassign rider', AppColors.info, _reassign, icon: Icons.swap_horiz_rounded),
              adminActionButton('Cancel order', AppColors.error, _cancel, icon: Icons.cancel_rounded),
            ]),
          const SizedBox(height: 18),
        ],
        const Text('History', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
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