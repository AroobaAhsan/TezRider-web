import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../../models/user_model.dart';
import '../../screens/chat_rooms_screen.dart';
import '../../services/user_lookup.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../controllers/admin_ops_controller.dart';
import '../models/admin_models.dart';
import '../widgets/admin_common.dart';
import 'admin_orders_tab.dart';

class AdminDisputesTab extends StatefulWidget {
  const AdminDisputesTab({super.key});
  @override
  State<AdminDisputesTab> createState() => _AdminDisputesTabState();
}

class _AdminDisputesTabState extends State<AdminDisputesTab> {
  final ops = Get.find<AdminOpsController>();
  final _supabase = Supabase.instance.client;
  String get _filter => ops.disputesFilter.value;
  bool _openingChat = false;

  static const _otherOutcome = 'Other';
  static const _outcomes = [
    'Refund customer',
    'In favour of vendor',
    'In favour of rider',
    'No action needed',
    'Other',
  ];

  String _vendorDisplay(String? vendorId) {
    if (vendorId == null || vendorId.isEmpty) return '';
    final user = ops.userById(vendorId);
    final store = ops.stores[vendorId];
    final storeName = (store?['store_name'] ?? user?.storeName ?? '').toString().trim();
    final userName = (user?.name ?? '').trim();
    if (storeName.isNotEmpty && userName.isNotEmpty && storeName.toLowerCase() != userName.toLowerCase()) {
      return '$storeName ($userName)';
    }
    return storeName.isNotEmpty ? storeName : userName;
  }

  Future<void> _openDisputeChat(
    AdminDispute d, {
    UserModel? customer,
    UserModel? vendor,
    String vendorLabel = '',
    UserModel? rider,
  }) async {
    if (_openingChat) return;

    final targets = <_ChatTarget>[];
    final byLower = d.by.toLowerCase();

    void addTarget(UserModel? u, String roleLabel, String display) {
      if (u == null || u.id.isEmpty) return;
      if (targets.any((t) => t.user.id == u.id)) return;
      targets.add(_ChatTarget(user: u, roleLabel: roleLabel, displayName: display));
    }

    // Prioritize the party who raised the dispute first
    if (byLower.contains('vendor')) {
      addTarget(vendor, 'Vendor', vendorLabel.isNotEmpty ? vendorLabel : (vendor?.name ?? 'Vendor'));
      addTarget(customer, 'Customer', customer?.name ?? 'Customer');
      addTarget(rider, 'Rider', rider?.name ?? 'Rider');
    } else if (byLower.contains('rider')) {
      addTarget(rider, 'Rider', rider?.name ?? 'Rider');
      addTarget(customer, 'Customer', customer?.name ?? 'Customer');
      addTarget(vendor, 'Vendor', vendorLabel.isNotEmpty ? vendorLabel : (vendor?.name ?? 'Vendor'));
    } else {
      addTarget(customer, 'Customer', customer?.name ?? 'Customer');
      addTarget(vendor, 'Vendor', vendorLabel.isNotEmpty ? vendorLabel : (vendor?.name ?? 'Vendor'));
      addTarget(rider, 'Rider', rider?.name ?? 'Rider');
    }

    _ChatTarget? chosen;
    if (targets.length == 1) {
      chosen = targets.first;
    } else if (targets.length > 1) {
      chosen = await Get.dialog<_ChatTarget>(
        AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('Start Dispute Chat', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose who you want to message about this dispute:',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              for (final t in targets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.cardBorder),
                    ),
                    tileColor: AppColors.bgLight,
                    leading: EngagingIconBadge(
                      icon: t.roleLabel == 'Vendor'
                          ? Icons.storefront_rounded
                          : (t.roleLabel == 'Rider' ? Icons.two_wheeler_rounded : Icons.person_rounded),
                      color: t.roleLabel == 'Vendor'
                          ? AppColors.accent
                          : (t.roleLabel == 'Rider' ? AppColors.primary : AppColors.info),
                      size: 38,
                      iconSize: 18,
                      circle: true,
                    ),
                    title: Text(t.displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    subtitle: Text(t.roleLabel, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                    trailing: const Icon(Icons.chat_bubble_rounded, size: 18, color: AppColors.primary),
                    onTap: () => Get.back(result: t),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          ],
        ),
      );
      if (chosen == null) return;
    } else {
      // Fallback: no user/order attached to this dispute row — pick from directory
      final candidates = ops.allUsers.where((u) => u.role != 'admin').toList();
      if (candidates.isEmpty) {
        adminSnack('No users available to chat with.', error: true);
        return;
      }
      chosen = await _pickAnyUserDialog(candidates);
      if (chosen == null) return;
    }

    await _openOrCreateRoom(chosen.user, chosen.displayName);
  }

  Future<_ChatTarget?> _pickAnyUserDialog(List<UserModel> users) {
    String q = '';
    return Get.dialog<_ChatTarget>(
      StatefulBuilder(
        builder: (ctx, setS) {
          final filtered = users.where((u) {
            if (q.isEmpty) return true;
            return u.name.toLowerCase().contains(q) ||
                u.role.toLowerCase().contains(q) ||
                (u.storeName ?? '').toLowerCase().contains(q);
          }).toList();
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Text('Select Person to Chat', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            content: SizedBox(
              width: 380,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    onChanged: (v) => setS(() => q = v.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      hintText: 'Search vendor, rider or customer...',
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final u = filtered[i];
                        final title = (u.storeName ?? '').isNotEmpty ? '${u.storeName} (${u.name})' : u.name;
                        return ListTile(
                          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          subtitle: Text(u.role.toUpperCase(), style: const TextStyle(fontSize: 11)),
                          trailing: const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: AppColors.primary),
                          onTap: () => Get.back(
                            result: _ChatTarget(user: u, roleLabel: u.role, displayName: title),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openOrCreateRoom(UserModel target, String displayName) async {
    setState(() => _openingChat = true);
    try {
      final email = _supabase.auth.currentUser?.email;
      if (email == null) {
        adminSnack('Please sign in again.', error: true);
        return;
      }
      final adminRec = await UserLookup.byEmail(email, columns: 'id');
      final adminId = adminRec?['id'];
      final targetId = int.tryParse(target.id);
      if (adminId == null || targetId == null) {
        adminSnack('Could not resolve user account for chat.', error: true);
        return;
      }

      // Check existing 1-on-1 room between adminId and targetId
      final existing = await _supabase
          .from('chat_rooms')
          .select('id')
          .or('and(user1_id.eq.$adminId,user2_id.eq.$targetId),and(user1_id.eq.$targetId,user2_id.eq.$adminId)')
          .limit(1) as List;

      int roomId;
      if (existing.isNotEmpty) {
        roomId = existing.first['id'] as int;
      } else {
        final created = await _supabase
            .from('chat_rooms')
            .insert({'user1_id': adminId, 'user2_id': targetId})
            .select('id')
            .single();
        roomId = created['id'] as int;
        try {
          await _supabase.from('chat_participants').insert([
            {'room_id': roomId, 'user_id': adminId},
            {'room_id': roomId, 'user_id': targetId},
          ]);
        } catch (_) {/* participant row may already be handled by trigger */}
      }

      await Get.to(() => ChatRoomsScreen(
            initialRoomId: roomId,
            initialTitle: displayName,
          ));
    } catch (e) {
      adminSnack('Could not open chat: $e', error: true);
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<void> _resolve(AdminDispute d) async {
    String outcome = _outcomes.first;
    final c = TextEditingController();
    final res = await Get.dialog<Map<String, String>>(StatefulBuilder(builder: (ctx, setS) {
      final needsReason = outcome == _otherOutcome;
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Resolve dispute', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(
              spacing: 6,
              children: _outcomes
                  .map((o) => ChoiceChip(
                        label: Text(
                          o,
                          style: TextStyle(
                            fontSize: 11,
                            color: o == outcome ? Colors.white : AppColors.textSecondary,
                          ),
                        ),
                        selected: o == outcome,
                        selectedColor: AppColors.primary,
                        onSelected: (_) => setS(() => outcome = o),
                      ))
                  .toList(),
            ),
            if (needsReason) ...[
              const SizedBox(height: 12),
              TextField(
                controller: c,
                maxLines: 3,
                autofocus: true,
                onChanged: (_) => setS(() {}),
                decoration: const InputDecoration(hintText: 'Reason / notes (required)'),
              ),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            onPressed: needsReason && c.text.trim().isEmpty
                ? null
                : () => Get.back(result: {
                      'o': outcome,
                      'r': needsReason ? c.text.trim() : outcome,
                    }),
            child: const Text('Resolve'),
          ),
        ],
      );
    }));
    c.dispose();
    if (res == null) return;
    final err = await ops.resolveDispute(d.id, res['o']!, res['r']!);
    err == null ? adminSnack('Dispute resolved') : adminSnack(err, error: true);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Obx(() => PortalSectionHeader(
                title: 'Dispute Resolution',
                subtitle: '${ops.disputes.where((d) => d.isOpen).length} open disputes needing review',
                icon: Icons.gavel_rounded,
                color: AppColors.error,
              )),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Obx(() => adminFilterChips<String>(
                values: const ['open', 'resolved', 'all'],
                selected: ops.disputesFilter.value,
                label: (v) => v[0].toUpperCase() + v.substring(1),
                onTap: (v) => ops.disputesFilter.value = v,
              )),
        ),
        const SizedBox(height: 10),
        Expanded(child: Obx(() {
          // Touch orders, users, and stores so cards update as soon as linked data arrives.
          ops.orders.length;
          ops.allUsers.length;
          ops.stores.length;

          final list = ops.disputes
              .where((d) => _filter == 'all' || (_filter == 'open' ? d.isOpen : !d.isOpen))
              .toList();
          if (list.isEmpty) {
            return Center(
              child: Text(
                ops.error.value ?? 'No disputes.',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            itemCount: list.length,
            itemBuilder: (_, i) => _card(list[i]),
          );
        })),
      ]),
    );
  }

  Widget _card(AdminDispute d) {
    final color = d.isOpen ? AppColors.error : AppColors.success;
    final order = d.orderId != null ? ops.orderById(d.orderId!) : null;
    final customer = ops.userById(d.userId ?? order?.userId);
    final vendorId = d.vendorId ?? order?.vendorId;
    final vendor = ops.userById(vendorId);
    final vendorName = _vendorDisplay(vendorId);
    final rider = ops.userById(d.riderId ?? order?.riderId);

    final byLower = d.by.toLowerCase();
    String raisedByLabel = 'Raised by ${d.by}';
    if (byLower.contains('vendor') && vendorName.isNotEmpty) {
      raisedByLabel = 'Raised by Vendor · $vendorName';
    } else if (byLower.contains('rider') && rider != null) {
      raisedByLabel = 'Raised by Rider · ${rider.name}';
    } else if (byLower.contains('customer') && customer != null) {
      raisedByLabel = 'Raised by Customer · ${customer.name}';
    } else if (customer != null && customer.name.isNotEmpty) {
      raisedByLabel = 'Raised by ${d.by} · ${customer.name}';
    }

    final timeLabel = d.createdAt == null
        ? '—'
        : '${adminDate(d.createdAt)}  (${timeago.format(d.createdAt!)})';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: adminCardDeco(border: d.isOpen ? AppColors.error : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              EngagingIconBadge(
                icon: d.isOpen ? Icons.report_problem_rounded : Icons.verified_rounded,
                color: color,
                size: 42,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.type, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(
                      raisedByLabel,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 13, color: AppColors.textHint),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            timeLabel,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              adminPill(d.status, color),
            ],
          ),
          if (d.orderId != null || customer != null || vendorName.isNotEmpty || rider != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (d.orderId != null && d.orderId!.isNotEmpty)
                  _partyChip(
                    icon: Icons.receipt_long_rounded,
                    label: 'Order #${d.orderId}',
                    color: AppColors.primary,
                    onTap: () => AdminOrderSheet.show(d.orderId!),
                  ),
                if (customer != null)
                  _partyChip(
                    icon: Icons.person_rounded,
                    label: 'Customer: ${customer.name}',
                    color: AppColors.pastelLavenderInk,
                  ),
                if (vendorName.isNotEmpty)
                  _partyChip(
                    icon: Icons.storefront_rounded,
                    label: 'Vendor: $vendorName',
                    color: AppColors.accent,
                  ),
                if (rider != null)
                  _partyChip(
                    icon: Icons.two_wheeler_rounded,
                    label: 'Rider: ${rider.name}',
                    color: AppColors.catGrocery,
                  ),
              ],
            ),
          ],
          if ((d.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.bgLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Text(
                d.description!,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
              ),
            ),
          ],
          if (!d.isOpen && (d.resolution ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Outcome: ${d.resolution}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            if ((d.resolutionNote ?? '').isNotEmpty && d.resolutionNote != d.resolution)
              Text('Note: ${d.resolutionNote}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
          if (d.isOpen) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: adminActionButton(
                    _openingChat ? 'Opening...' : 'Chat',
                    AppColors.info,
                    () => _openDisputeChat(
                      d,
                      customer: customer,
                      vendor: vendor,
                      vendorLabel: vendorName,
                      rider: rider,
                    ),
                    icon: Icons.chat_bubble_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: adminActionButton(
                    'Resolve',
                    AppColors.success,
                    () => _resolve(d),
                    icon: Icons.check_circle_rounded,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _partyChip({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
    return onTap == null
        ? child
        : InkWell(borderRadius: BorderRadius.circular(10), onTap: onTap, child: child);
  }
}

class _ChatTarget {
  final UserModel user;
  final String roleLabel;
  final String displayName;
  _ChatTarget({
    required this.user,
    required this.roleLabel,
    required this.displayName,
  });
}
