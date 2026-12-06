import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../controllers/admin_ops_controller.dart';
import '../widgets/admin_common.dart';
import 'admin_user_sheet.dart';

class AdminCustomersTab extends StatefulWidget {
  const AdminCustomersTab({super.key});
  @override
  State<AdminCustomersTab> createState() => _AdminCustomersTabState();
}

class _AdminCustomersTabState extends State<AdminCustomersTab> {
  final ops = Get.find<AdminOpsController>();
  String _filter = 'all';
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Obx(() => PortalSectionHeader(
                title: 'Customers Directory',
                subtitle: '${ops.customers.length} registered customer accounts',
                icon: Icons.groups_rounded,
                color: AppColors.pastelLavenderInk,
              )),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: const InputDecoration(
                hintText: 'Search name, email or phone', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: adminFilterChips<String>(
            values: const ['all', 'active', 'suspended', 'blocked'], selected: _filter,
            label: (v) => v[0].toUpperCase() + v.substring(1),
            onTap: (v) => setState(() => _filter = v),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(child: Obx(() {
          final err = ops.error.value;
          final list = ops.customers.where((u) {
            if (_filter != 'all' && u.accountStatus != _filter) return false;
            if (_q.isEmpty) return true;
            return u.name.toLowerCase().contains(_q) ||
                u.email.toLowerCase().contains(_q) ||
                (u.phone ?? '').contains(_q);
          }).toList();
          if (list.isEmpty) {
            return Center(child: Text(err ?? 'No customers found.',
                style: const TextStyle(color: AppColors.textSecondary)));
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final u = list[i];
              final n = ops.orders.where((o) => o.userId == u.id).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PortalSurfaceCard(
                  onTap: () => AdminUserSheet.show(u.id),
                  padding: const EdgeInsets.all(16),
                  radius: 18,
                  child: Row(children: [
                    Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.primary.withValues(alpha: 0.16),
                            AppColors.primaryLight.withValues(alpha: 0.08),
                          ],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
                      ),
                      child: Center(
                        child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase(),
                            style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u.name.isEmpty ? 'Unnamed' : u.name,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                      Text(u.email, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                      Text('$n orders placed', style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                    ])),
                    adminPill(u.accountStatus, accountStatusColor(u.accountStatus)),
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
