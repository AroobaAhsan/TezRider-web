import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../../../controllers/vendor_controller.dart';
import '../../../services/order_workflow_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/product_variants.dart';
import '../../../widgets/engaging_ui.dart';

/// Order and tailoring-job cards shown on the vendor dashboard.

/// Safely shortens an id string for display — never crashes on short ids.
String shortOrderId(dynamic id, [int len = 6]) {
  final s = id?.toString() ?? '------';
  return s.length < len ? s : s.substring(0, len);
}

/// Badge / pill colour for a vendor order status.
Color vendorOrderStatusColor(String s) {
  switch (s) {
    case 'pending':
    case 'pending_prescription':
      return AppColors.warning;
    case 'accepted':
    case 'preparing':
      return AppColors.info;
    case 'ready':
    case 'ready_for_pickup':
    case 'waiting_for_rider':
      return AppColors.pastelLavenderInk;
    case 'rider_assigned':
    case 'rider_at_vendor':
    case 'picked_up':
    case 'on_the_way':
      return AppColors.accent;
    case 'delivered':
      return AppColors.success;
    case 'cancelled':
    case 'rejected':
    case 'prescription_rejected':
    case 'delivery_exception':
      return AppColors.error;
    default:
      return AppColors.textHint;
  }
}

/// Text for a vendor order status (same wording as the app).
String vendorOrderStatusLabel(String s) {
  switch (s) {
    case 'pending':
      return 'Awaiting Confirmation';
    case 'pending_prescription':
      return 'Prescription review';
    case 'accepted':
      return 'Accepted';
    case 'preparing':
      return 'Preparing';
    case 'ready':
      return 'Ready · other stores';
    case 'ready_for_pickup':
      return 'Ready for Pickup';
    case 'waiting_for_rider':
      return 'Finding a Rider';
    case 'rider_assigned':
      return 'Rider Assigned';
    case 'rider_at_vendor':
      return 'Rider at Store';
    case 'picked_up':
      return 'Picked Up';
    case 'on_the_way':
      return 'On the Way';
    case 'delivered':
      return 'Delivered';
    case 'rejected':
      return 'Rejected';
    case 'cancelled':
      return 'Cancelled';
    case 'prescription_rejected':
      return 'Prescription rejected';
    case 'delivery_exception':
      return 'Delivery Issue';
    default:
      final t = s.replaceAll('_', ' ');
      return t.isEmpty ? 'Unknown' : t[0].toUpperCase() + t.substring(1);
  }
}

/// Full-width action button of the order cards (filled or outlined).
Widget vendorActionButton(String label, Color color, bool filled, VoidCallback onTap) {
  return SizedBox(
    width: double.infinity,
    height: 44,
    child: filled
        ? ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
            ),
            child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: color,
              side: BorderSide(color: color),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
            ),
            child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
  );
}

/// One order in the vendor's Orders queue, with its accept / reject /
/// preparing / ready actions (server workflow, same as the app).
class VendorOrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final VendorController vendorCtrl;

  /// Opens the prescription review screen for the given vendor id.
  final void Function(dynamic vendorId) onOpenPrescriptions;

  const VendorOrderCard({
    super.key,
    required this.order,
    required this.vendorCtrl,
    required this.onOpenPrescriptions,
  });

  static const _rejectReasons = [
    'Item(s) out of stock',
    'Store is too busy right now',
    'Store is closing',
    'Unable to prepare this order',
  ];

  Future<void> _reject() async {
    final ctrl = TextEditingController();
    String? picked = _rejectReasons.first;
    final reason = await Get.dialog<String>(
      StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Reject order?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('The customer will see this reason.'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final r in [..._rejectReasons, 'other'])
                      ChoiceChip(
                        label: Text(r == 'other' ? 'Other' : r),
                        selected: picked == r,
                        onSelected: (_) => setSt(() => picked = r),
                      ),
                  ],
                ),
                if (picked == 'other')
                  TextField(
                    controller: ctrl,
                    maxLength: 140,
                    decoration: const InputDecoration(hintText: 'Reason for the customer'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Get.back(), child: const Text('Back')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
              onPressed: () {
                final r = picked == 'other' ? ctrl.text.trim() : (picked ?? '');
                if (r.isEmpty) return;
                Get.back(result: r);
              },
              child: const Text('Reject Order'),
            ),
          ],
        ),
      ),
    );
    if (reason == null || reason.isEmpty) return;
    final res = await vendorCtrl.rejectOrder(order, reason);
    Get.snackbar(res.success ? 'Order Rejected' : 'Could not reject', res.message,
        snackPosition: SnackPosition.BOTTOM);
  }

  List<Widget> _stageSection(String status, Map<String, dynamic>? orderInfo) {
    final o = order;
    final key = o['id'].toString();
    final rider = o['rider'] as Map<String, dynamic>?;
    final riderName = (rider?['name'] ?? 'The rider').toString();
    final riderPhone = (rider?['phone'] ?? '').toString();
    final reason = orderInfo?['rejection_reason']?.toString();

    Widget action(String label, Color color, bool filled, Future<void> Function() run) => Obx(() {
          final busy = vendorCtrl.busyOrders.contains(key);
          return vendorActionButton(busy ? 'Please wait…' : label, color, filled, busy ? () {} : () => run());
        });

    Future<void> show(Future<WorkflowResult> f, String okTitle) async {
      final res = await f;
      Get.snackbar(res.success ? okTitle : 'Action not completed', res.message,
          snackPosition: SnackPosition.BOTTOM);
    }

    const header = <Widget>[
      SizedBox(height: 14),
      Divider(color: AppColors.divider, height: 1),
      SizedBox(height: 14),
    ];

    switch (status) {
      case 'pending_prescription':
        return [
          ...header,
          action('Review Prescription', AppColors.primary, true, () async => onOpenPrescriptions(o['vendor_id'])),
        ];
      case 'pending':
        return [
          ...header,
          Row(children: [
            Expanded(child: action('Reject', AppColors.error, false, _reject)),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: action('Accept Order', AppColors.primary, true, () async {
                final hasPresc = o['requires_prescription'] == true || orderInfo?['has_prescription_items'] == true;
                final prescStatus = orderInfo?['prescription_status']?.toString();
                if (hasPresc && prescStatus != null && prescStatus != 'approved' && prescStatus != 'not_required') {
                  Get.snackbar(
                    'Prescription Review Required',
                    'Review and approve the prescription before accepting this medicine order.',
                    backgroundColor: AppColors.warning,
                    colorText: Colors.black,
                  );
                  return;
                }
                await show(vendorCtrl.acceptOrder(o), 'Order Accepted');
              }),
            ),
          ]),
        ];
      case 'accepted':
        return [
          ...header,
          Row(children: [
            Expanded(
              child: action('Start Preparing', AppColors.info, false,
                  () => show(vendorCtrl.markPreparing(o), 'Preparing')),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: action('Mark as Ready', AppColors.success, true,
                  () => show(vendorCtrl.markReady(o), 'Order Ready')),
            ),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _reject,
              child: const Text('Can\'t fulfil? Reject order', style: TextStyle(color: AppColors.error)),
            ),
          ),
        ];
      case 'preparing':
        return [
          ...header,
          action('Mark as Ready', AppColors.success, true, () => show(vendorCtrl.markReady(o), 'Order Ready')),
        ];
      case 'ready':
        return [
          ...header,
          _stageBanner(Icons.hourglass_top_rounded, AppColors.info,
              'Your part is ready. Waiting for the other store(s) in this order.'),
        ];
      case 'ready_for_pickup':
      case 'waiting_for_rider':
        return [
          ...header,
          _stageBanner(Icons.search_rounded, AppColors.pastelLavenderInk, 'Finding the nearest available rider…',
              spinner: true),
        ];
      case 'rider_assigned':
        return [
          ...header,
          _stageBanner(Icons.two_wheeler_rounded, AppColors.accent,
              '$riderName is on the way to your store.${riderPhone.isEmpty ? '' : ' · $riderPhone'}'),
        ];
      case 'rider_at_vendor':
        return [
          ...header,
          _stageBanner(Icons.location_on_rounded, AppColors.accent,
              '$riderName has arrived. Hand over the order.${riderPhone.isEmpty ? '' : ' · $riderPhone'}'),
        ];
      case 'picked_up':
      case 'on_the_way':
        return [
          ...header,
          _stageBanner(Icons.check_circle_rounded, AppColors.success,
              'Collected by $riderName · on the way to the customer.'),
        ];
      case 'rejected':
      case 'cancelled':
        if (reason == null || reason.isEmpty) return const [];
        return [
          ...header,
          _stageBanner(Icons.info_outline_rounded, AppColors.error, 'Reason: $reason'),
        ];
      case 'delivery_exception':
        return [
          ...header,
          _stageBanner(Icons.report_problem_rounded, AppColors.error,
              'The rider reported a delivery issue. Support is reviewing it.'),
        ];
      default:
        return const [];
    }
  }

  Widget _stageBanner(IconData icon, Color color, String text, {bool spinner = false}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          if (spinner)
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: color))
          else
            Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    final date = o['created_at'] != null ? DateTime.tryParse(o['created_at']) : null;
    final status = (o['status'] ?? 'pending').toString();

    final orderInfo = o['orders'] as Map<String, dynamic>?;
    final customer = orderInfo?['users'] as Map<String, dynamic>?;
    final customerName = customer?['name'] as String?;
    final customerPhone = customer?['phone'] as String?;
    final address = orderInfo?['delivery_address'] as String?;

    final items = (o['order_items'] as List?) ?? const [];
    final itemsSummary = items.map((it) {
      final p = it['products'] as Map<String, dynamic>?;
      // Size / colour the customer picked (clothing).
      final variant = ProductVariants.describe(
        size: it['selected_size']?.toString(),
        color: it['selected_color']?.toString(),
      );
      final baseName = p?['name'] ?? 'Item';
      final name = variant.isEmpty ? baseName : '$baseName [$variant]';
      final qty = it['quantity'] ?? 1;
      final sa = it['selected_addons'];
      final extras = <String>[];
      if (sa is List) {
        for (final a in sa) {
          if (a is Map && (a['name'] ?? '').toString().isNotEmpty) {
            final q = a['qty'] ?? 1;
            extras.add(q == 1 ? '${a['name']}' : '${a['name']} x$q');
          }
        }
      }
      return extras.isEmpty ? '${qty}x $name' : '${qty}x $name (+ ${extras.join(', ')})';
    }).join('\n');

    final col = vendorOrderStatusColor(status);
    final hasPresc = o['requires_prescription'] == true ||
        orderInfo?['has_prescription_items'] == true ||
        status == 'pending_prescription';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PortalSurfaceCard(
        padding: const EdgeInsets.all(18),
        radius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    EngagingIconBadge(icon: Icons.receipt_long_rounded, color: col, size: 40, iconSize: 19),
                    const SizedBox(width: 12),
                    Text(
                      'Order #${shortOrderId(o['id'])}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary),
                    ),
                  ],
                ),
                StatusPillBadge(label: vendorOrderStatusLabel(status), color: col),
              ],
            ),
            const SizedBox(height: 12),
            if (orderInfo?['delivery_speed'] == 'express') ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt_rounded, size: 14, color: AppColors.warning),
                    SizedBox(width: 4),
                    Text(
                      'EXPRESS — prepare first',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.warning),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (itemsSummary.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.shopping_basket_outlined, color: AppColors.textHint, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      itemsSummary,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      maxLines: 8,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            if (customerName != null) ...[
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, color: AppColors.textHint, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      customerPhone != null ? '$customerName · $customerPhone' : customerName,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            if (address != null && address.isNotEmpty) ...[
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, color: AppColors.textHint, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      address,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            Row(
              children: [
                const Icon(Icons.payments_outlined, color: AppColors.textHint, size: 16),
                const SizedBox(width: 6),
                Text(
                  'PKR ${o['sub_total']}',
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                if (date != null)
                  Text(
                    timeago.format(date),
                    style: const TextStyle(color: AppColors.textHint, fontSize: 11, fontWeight: FontWeight.w500),
                  ),
              ],
            ),
            if (o['customer_declaration_accepted'] == true || orderInfo?['customer_declaration_accepted'] == true) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                ),
                child: const Row(children: [
                  Icon(Icons.verified_user_rounded, size: 16, color: AppColors.success),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Customer accepted the medicine responsibility declaration',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.success)),
                  ),
                ]),
              ),
            ],
            if (hasPresc && status != 'pending_prescription') ...[
              const SizedBox(height: 10),
              Builder(builder: (context) {
                final prescStatus = orderInfo?['prescription_status']?.toString() ?? 'pending';
                final isAppr = prescStatus == 'approved';
                final isRej = prescStatus == 'rejected' || status == 'prescription_rejected';
                final color = isAppr ? AppColors.success : (isRej ? AppColors.error : AppColors.warning);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isAppr
                            ? Icons.verified_user_rounded
                            : (isRej ? Icons.cancel_outlined : Icons.medical_services_outlined),
                        size: 16,
                        color: color,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isAppr
                              ? 'Prescription Approved'
                              : (isRej ? 'Prescription Rejected' : 'Doctor Prescription Required'),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
                        ),
                      ),
                      if (!isAppr && !isRej)
                        TextButton(
                          onPressed: () => onOpenPrescriptions(o['vendor_id']),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Review', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                        ),
                    ],
                  ),
                );
              }),
            ],
            ..._stageSection(status, orderInfo),
          ],
        ),
      ),
    );
  }
}

/// One stitching / alteration job in the Tailoring tab.
class TailoringJobCard extends StatelessWidget {
  final Map<String, dynamic> job;
  final VendorController vendorCtrl;

  const TailoringJobCard({super.key, required this.job, required this.vendorCtrl});

  @override
  Widget build(BuildContext context) {
    final o = job;
    final date = o['created_at'] != null ? DateTime.tryParse(o['created_at']) : null;
    final status = (o['status']?.toString() ?? 'pending').toLowerCase();

    Widget divider() => const Column(children: [
          SizedBox(height: 14),
          Divider(color: AppColors.divider, height: 1),
          SizedBox(height: 14),
        ]);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PortalSurfaceCard(
        padding: const EdgeInsets.all(18),
        radius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const EngagingIconBadge(
                      icon: Icons.checkroom_rounded,
                      color: AppColors.catTailoring,
                      size: 40,
                      iconSize: 19,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Job #${shortOrderId(o['id'])}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary),
                    ),
                  ],
                ),
                StatusPillBadge(label: status.replaceAll('_', ' '), color: AppColors.catTailoring),
              ],
            ),
            if (o['instructions'] != null) ...[
              const SizedBox(height: 10),
              Text(o['instructions'].toString(), style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ],
            const SizedBox(height: 8),
            if (date != null)
              Text(
                timeago.format(date),
                style: const TextStyle(color: AppColors.textHint, fontSize: 11, fontWeight: FontWeight.w500),
              ),
            // New booking: accept (a rider collects the cloth) or decline.
            if (status == 'pending' || status == 'awaiting_tailor') ...[
              divider(),
              Row(children: [
                Expanded(
                  flex: 2,
                  child: vendorActionButton('Accept & Pickup', AppColors.catTailoring, true,
                      () => vendorCtrl.updateTailoringStatus(o['id'], 'pickup_requested')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: vendorActionButton('Decline', AppColors.error, false,
                      () => vendorCtrl.updateTailoringStatus(o['id'], 'rejected')),
                ),
              ]),
            ] else if (status == 'picked_up_from_customer') ...[
              divider(),
              vendorActionButton('Cloth Received — Start Stitching', AppColors.catTailoring, true,
                  () => vendorCtrl.updateTailoringStatus(o['id'], 'delivered_to_tailor')),
            ] else if (status == 'delivered_to_tailor') ...[
              divider(),
              vendorActionButton('Mark Ready for Customer', AppColors.catTailoring, true,
                  () => vendorCtrl.updateTailoringStatus(o['id'], 'ready_for_customer')),
            ],
          ],
        ),
      ),
    );
  }
}
