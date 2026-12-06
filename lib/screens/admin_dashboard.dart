import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../admin/controllers/admin_ops_controller.dart';
import '../admin/models/admin_models.dart';
import '../admin/screens/admin_customers_tab.dart';
import '../admin/screens/admin_disputes_tab.dart';
import '../admin/screens/admin_orders_tab.dart';
import '../admin/screens/admin_products_tab.dart';
import '../admin/screens/admin_user_sheet.dart';
import '../admin/screens/admin_finance_tab.dart';
import '../admin/widgets/commission_settings_dialog.dart';
import '../controllers/admin_controller.dart';
import '../controllers/auth_controller.dart';
import '../models/user_model.dart';
import '../services/financial_service.dart';
import '../theme/app_theme.dart';
import '../web/web_shell.dart';
import '../widgets/cnic_review_sheet.dart';
import '../widgets/dashboard_common.dart';
import '../widgets/engaging_ui.dart';
import '../widgets/portal_charts.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _tab = 0;
  int _chartDays = 7; // 7 | 14 | 30
  bool _chartRevenueMode = false;
  String _riderFilter = 'all';
  String _riderQuery = '';
  String _vendorFilter = 'all';
  String _vendorQuery = '';

  final AdminController adminCtrl = Get.put(AdminController());
  final AdminOpsController opsCtrl = Get.put(AdminOpsController());

  @override
  void initState() {
    super.initState();
    showDashboardWelcome(
      this,
      message: 'Operations dashboard & live statistics are ready.',
      icon: Icons.admin_panel_settings_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      body: Obx(() {
        if (adminCtrl.isLoading.value) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2.5),
          );
        }
        final stack = IndexedStack(index: _tab, children: [
          _overviewTab(),
          _ridersTab(),
          _vendorsTab(),
          const AdminCustomersTab(),
          const AdminOrdersTab(),
          const AdminDisputesTab(),
          const AdminProductsTab(),
          const AdminFinanceTab(),
        ]);

        if (!isWideLayout(context)) return stack;

        final pendingRiders = adminCtrl.riders.where((r) => r.verificationStatus == 'pending').length;
        final pendingVendors = adminCtrl.vendors.where((v) => v.verificationStatus == 'pending').length;
        final liveOrders = opsCtrl.orders.where((o) => o.isLive).length;
        final openDisputes = opsCtrl.disputes.where((d) => d.isOpen).length;

        return WebShell(
          title: 'TezRider',
          subtitle: 'Admin portal',
          index: _tab,
          onSelect: (i) => setState(() => _tab = i),
          liveStatusText: '$liveOrders live orders',
          badges: {
            1: pendingRiders,
            2: pendingVendors,
            4: liveOrders,
            5: openDisputes,
          },
          headerActions: [
            HeaderIconButton(
              tooltip: 'Refresh data',
              icon: Icons.refresh_rounded,
              onTap: () => opsCtrl.reload(),
            ),
          ],
          items: const [
            WebNavItem(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Overview'),
            WebNavItem(Icons.two_wheeler_outlined, Icons.two_wheeler_rounded, 'Riders'),
            WebNavItem(Icons.storefront_outlined, Icons.storefront_rounded, 'Vendors'),
            WebNavItem(Icons.people_alt_outlined, Icons.people_alt_rounded, 'Customers'),
            WebNavItem(Icons.shopping_bag_outlined, Icons.shopping_bag_rounded, 'Orders'),
            WebNavItem(Icons.gavel_outlined, Icons.gavel_rounded, 'Disputes'),
            WebNavItem(Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Products'),
            WebNavItem(Icons.account_balance_outlined, Icons.account_balance_rounded, 'Finance'),
          ],
          child: stack,
        );
      }),
      bottomNavigationBar: isWideLayout(context) ? null : _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return DashboardBottomNav(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(0, Icons.grid_view_rounded, Icons.grid_view_outlined, 'Overview'),
            _navItem(1, Icons.two_wheeler_rounded, Icons.two_wheeler_outlined, 'Riders'),
            _navItem(2, Icons.storefront_rounded, Icons.storefront_outlined, 'Vendors'),
            _navItem(3, Icons.people_alt_rounded, Icons.people_alt_outlined, 'Customers'),
            _navItem(4, Icons.shopping_bag_rounded, Icons.shopping_bag_outlined, 'Orders'),
            _navItem(5, Icons.gavel_rounded, Icons.gavel_outlined, 'Disputes'),
            _navItem(6, Icons.inventory_2_rounded, Icons.inventory_2_outlined, 'Products'),
            _navItem(7, Icons.account_balance_rounded, Icons.account_balance_outlined, 'Finance'),
          ],
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData activeIcon, IconData defaultIcon, String label) {
    return BottomNavPill(
      selected: _tab == index,
      activeIcon: activeIcon,
      icon: defaultIcon,
      label: label,
      onTap: () => setState(() => _tab = index),
      margin: const EdgeInsets.symmetric(horizontal: 3),
      horizontalPadding: 12,
      labelGap: 6,
      fontSize: 11.5,
    );
  }

  // ───────────────────────── OVERVIEW TAB ─────────────────────────

  Widget _overviewTab() {
    final wide = isWideLayout(context);

    return CustomScrollView(
      slivers: [
        if (!wide)
          SliverAppBar(
            backgroundColor: AppColors.bgLight,
            elevation: 0,
            floating: true,
            snap: true,
            automaticallyImplyLeading: false,
            title: Row(
              children: const [
                EngagingIconBadge(
                  icon: Icons.admin_panel_settings_rounded,
                  color: AppColors.primary,
                  size: 36,
                  iconSize: 18,
                ),
                SizedBox(width: 10),
                Text(
                  'TezRider Admin',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded, color: AppColors.primary),
                onPressed: () => opsCtrl.reload(),
              ),
              IconButton(
                tooltip: 'Log out',
                icon: const Icon(Icons.logout_rounded, color: AppColors.error),
                onPressed: () => Get.find<AuthController>().logout(),
              ),
            ],
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(wide ? 20 : 16, wide ? 12 : 4, wide ? 20 : 16, 48),
          sliver: SliverToBoxAdapter(
            child: Obx(() {
              final allOrders = opsCtrl.orders;
              final totalOrders = allOrders.length;
              final liveOrders = allOrders.where((o) => o.isLive).length;
              final delivered = allOrders.where((o) => o.status == 'delivered').length;
              final cancelled = allOrders.where((o) => o.status == 'cancelled').length;
              final openDisputes = opsCtrl.disputes.where((d) => d.isOpen).length;
              final totalDisputes = opsCtrl.disputes.length;
              final resolvedDisputes = totalDisputes - openDisputes;
              final activeRiders = opsCtrl.activeRiders.length;
              final vendorCount = adminCtrl.vendors.length;
              final customers = opsCtrl.customers.length;
              final products = opsCtrl.products.length;
              final totalRevenue = allOrders
                  .where((o) => !o.isVoidOrInactive)
                  .fold<double>(0, (s, o) => s + o.amount);
              final companyCommission = opsCtrl.totalCompanyCommission;
              final riderNetEarnings = opsCtrl.totalRiderNetEarnings;
              final submissionFees = opsCtrl.totalSubmissionFees;
              final voidOrRefunded = opsCtrl.voidOrRefundedCount;
              final cfg = opsCtrl.feeConfig.value;

              final pendingRiders = adminCtrl.riders.where((r) => r.verificationStatus == 'pending').toList();
              final pendingVendors = adminCtrl.vendors.where((v) => v.verificationStatus == 'pending').toList();
              final approvedPartners = adminCtrl.riders.where((r) => r.verificationStatus == 'approved').length +
                  adminCtrl.vendors.where((v) => v.verificationStatus == 'approved').length;
              final totalPartners = adminCtrl.riders.length + adminCtrl.vendors.length;

              final dailyPoints = _buildOrderSeries(allOrders, _chartDays, _chartRevenueMode);
              final weeklyBarPoints = _buildOrderSeries(allOrders, 7, false);
              final sparkOrders = weeklyBarPoints.map((e) => e.value).toList();

              final fulfillmentRate = totalOrders == 0 ? 0.0 : delivered / totalOrders;
              final approvalRate = totalPartners == 0 ? 1.0 : approvedPartners / totalPartners;
              final disputeRate = totalDisputes == 0 ? 1.0 : resolvedDisputes / totalDisputes;

              void openOrders(String f) {
                opsCtrl.ordersFilter.value = f;
                setState(() => _tab = 4);
              }

              void openDisputes_(String f) {
                opsCtrl.disputesFilter.value = f;
                setState(() => _tab = 5);
              }

              final mainColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _heroBanner(liveOrders, totalRevenue, () => openOrders('live')),
                  const SizedBox(height: 16),
                  _kpiGrid(
                    wide: wide,
                    totalOrders: totalOrders,
                    liveOrders: liveOrders,
                    delivered: delivered,
                    openDisputes: openDisputes,
                    activeRiders: activeRiders,
                    vendorCount: vendorCount,
                    customers: customers,
                    products: products,
                    sparkOrders: sparkOrders,
                    openOrders: openOrders,
                    openDisputes_: openDisputes_,
                  ),
                  const SizedBox(height: 16),
                  _financialKpiSection(
                    wide: wide,
                    companyCommission: companyCommission,
                    riderNetEarnings: riderNetEarnings,
                    submissionFees: submissionFees,
                    voidOrRefunded: voidOrRefunded + cancelled,
                    cfg: cfg,
                    openOrders: openOrders,
                  ),
                  const SizedBox(height: 18),
                  _trendChartCard(dailyPoints, totalOrders, totalRevenue),
                  const SizedBox(height: 16),
                  // Side by side only when the main column itself has room;
                  // otherwise the donut legend gets squeezed and overflows.
                  LayoutBuilder(builder: (context, c) {
                    if (wide && c.maxWidth >= 760) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _statusBreakdownCard(totalOrders, liveOrders, delivered, cancelled)),
                          const SizedBox(width: 16),
                          Expanded(child: _weeklyBarCard(weeklyBarPoints)),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _statusBreakdownCard(totalOrders, liveOrders, delivered, cancelled),
                        const SizedBox(height: 16),
                        _weeklyBarCard(weeklyBarPoints),
                      ],
                    );
                  }),
                ],
              );

              final inspectorColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _commissionConfigCard(cfg),
                  const SizedBox(height: 16),
                  _quickShortcutsCard(
                    pendingRiders: pendingRiders.length,
                    pendingVendors: pendingVendors.length,
                    liveOrders: liveOrders,
                    openDisputes: openDisputes,
                    openOrders: openOrders,
                    openDisputes_: openDisputes_,
                  ),
                  const SizedBox(height: 16),
                  _healthRingsCard(
                    fulfillmentRate: fulfillmentRate,
                    approvalRate: approvalRate,
                    disputeRate: disputeRate,
                    delivered: delivered,
                    totalOrders: totalOrders,
                    approvedPartners: approvedPartners,
                    totalPartners: totalPartners,
                    resolvedDisputes: resolvedDisputes,
                    totalDisputes: totalDisputes,
                  ),
                  const SizedBox(height: 16),
                  _pendingApprovalsCard(pendingRiders, pendingVendors),
                ],
              );

              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: mainColumn),
                    const SizedBox(width: 18),
                    Expanded(flex: 4, child: inspectorColumn),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  mainColumn,
                  const SizedBox(height: 18),
                  inspectorColumn,
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  List<ChartPoint> _buildOrderSeries(List<AdminOrder> orders, int daysCount, bool revenueMode) {
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final points = <ChartPoint>[];

    for (var i = daysCount - 1; i >= 0; i--) {
      final day = startToday.subtract(Duration(days: i));
      final matching = orders.where((o) {
        final d = o.createdAt;
        if (d == null) return false;
        return d.year == day.year && d.month == day.month && d.day == day.day;
      }).toList();

      final val = revenueMode
          ? matching.where((o) => !o.isVoidOrInactive).fold<double>(0, (s, o) => s + o.amount)
          : matching.length.toDouble();

      final label = daysCount <= 7 ? weekdays[day.weekday - 1] : '${day.day}/${day.month}';
      final tip = revenueMode
          ? '${day.day}/${day.month}: PKR ${val.toStringAsFixed(0)} (${matching.length} orders)'
          : '${day.day}/${day.month}: ${matching.length} order(s)';
      points.add(ChartPoint(label, val, tooltip: tip));
    }
    return points;
  }

  Widget _heroBanner(int liveOrders, double totalRevenue, VoidCallback onOpenLive) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: dashboardHeroDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HeroBadgePill(icon: Icons.radar_rounded, label: 'LIVE OPERATIONS CONTROL'),
                const SizedBox(height: 10),
                const Text(
                  'Platform Pulse & Statistics',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$liveOrders active orders in transit · Total volume PKR ${_compactNum(totalRevenue)}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: onOpenLive,
                      icon: const Icon(Icons.bolt_rounded, size: 17),
                      label: const Text('Inspect Live Orders', style: TextStyle(fontSize: 12.5)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openCommissionSettingsDialog,
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Commission & Fees', style: TextStyle(fontSize: 12.5)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
            ),
            child: const Icon(Icons.insights_rounded, color: Colors.white, size: 34),
          ),
        ],
      ),
    );
  }

  Widget _kpiGrid({
    required bool wide,
    required int totalOrders,
    required int liveOrders,
    required int delivered,
    required int openDisputes,
    required int activeRiders,
    required int vendorCount,
    required int customers,
    required int products,
    required List<double> sparkOrders,
    required void Function(String) openOrders,
    required void Function(String) openDisputes_,
  }) {
    final cards = <Widget>[
      MetricStatCard(
        label: 'Total Orders',
        value: '$totalOrders',
        icon: Icons.shopping_bag_rounded,
        cornerIcon: Icons.trending_up_rounded,
        color: AppColors.primary,
        sparkline: sparkOrders,
        onTap: () => openOrders('all'),
      ),
      MetricStatCard(
        label: 'Live Orders',
        value: '$liveOrders',
        icon: Icons.local_shipping_rounded,
        color: AppColors.info,
        pillText: 'ACTIVE',
        onTap: () => openOrders('live'),
      ),
      MetricStatCard(
        label: 'Delivered',
        value: '$delivered',
        icon: Icons.verified_rounded,
        color: AppColors.success,
        pillText: totalOrders == 0 ? '0%' : '${((delivered / totalOrders) * 100).round()}%',
        onTap: () => openOrders('delivered'),
      ),
      MetricStatCard(
        label: 'Open Disputes',
        value: '$openDisputes',
        icon: Icons.gavel_rounded,
        color: AppColors.error,
        pillText: openDisputes > 0 ? 'ACTION' : 'CLEAR',
        onTap: () => openDisputes_('open'),
      ),
      MetricStatCard(
        label: 'Active Riders',
        value: '$activeRiders',
        icon: Icons.two_wheeler_rounded,
        color: AppColors.catGrocery,
        onTap: () => setState(() => _tab = 1),
      ),
      MetricStatCard(
        label: 'Vendors',
        value: '$vendorCount',
        icon: Icons.storefront_rounded,
        color: AppColors.accent,
        onTap: () => setState(() => _tab = 2),
      ),
      MetricStatCard(
        label: 'Customers',
        value: '$customers',
        icon: Icons.groups_rounded,
        color: AppColors.pastelLavenderInk,
        onTap: () => setState(() => _tab = 3),
      ),
      MetricStatCard(
        label: 'Products',
        value: '$products',
        icon: Icons.inventory_2_rounded,
        color: AppColors.primaryLight,
        onTap: () => setState(() => _tab = 6),
      ),
    ];

    return ResponsiveCardGrid(wide: wide, children: cards);
  }

  Widget _financialKpiSection({
    required bool wide,
    required double companyCommission,
    required double riderNetEarnings,
    required double submissionFees,
    required int voidOrRefunded,
    required FeeConfig cfg,
    required void Function(String) openOrders,
  }) {
    final cards = <Widget>[
      MetricStatCard(
        label: 'Company Commission',
        value: 'Rs. ${_compactNum(companyCommission)}',
        icon: Icons.account_balance_rounded,
        color: AppColors.primary,
        pillText: '${cfg.companyCommissionPercent.toStringAsFixed(0)}%',
        onTap: () => openOrders('delivered'),
      ),
      MetricStatCard(
        label: 'Rider Net Payouts',
        value: 'Rs. ${_compactNum(riderNetEarnings)}',
        icon: Icons.two_wheeler_rounded,
        color: AppColors.success,
        pillText: '${cfg.riderSharePercent.toStringAsFixed(0)}%',
        onTap: () => openOrders('delivered'),
      ),
      MetricStatCard(
        label: 'Submission Fees',
        value: 'Rs. ${_compactNum(submissionFees)}',
        icon: Icons.receipt_long_rounded,
        color: AppColors.info,
        pillText: cfg.submissionFeeMode == 'fixed' ? 'FIXED' : '${cfg.submissionFeeValue.toStringAsFixed(1)}%',
        onTap: _openCommissionSettingsDialog,
      ),
      MetricStatCard(
        label: 'Cancelled / Void',
        value: '$voidOrRefunded',
        icon: Icons.block_rounded,
        color: AppColors.error,
        pillText: '0 PAYOUT',
        onTap: () => openOrders('voided'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            'Commission & Fee Ledger (Live Supabase)',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
          ),
        ),
        ResponsiveCardGrid(wide: wide, children: cards),
      ],
    );
  }

  Widget _commissionConfigCard(FeeConfig cfg) {
    final sampleSplit = FinancialService.computeCommissionBreakdown(
      deliveryAmount: 200,
      orderStatus: 'delivered',
      paymentStatus: 'paid',
      config: cfg,
    );
    final sampleSubFee = FinancialService.computeSubmissionFee(1000, cfg);

    return PortalSurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const EngagingIconBadge(
                icon: Icons.percent_rounded,
                color: AppColors.primary,
                size: 38,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Commission & Fee Rules',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                    ),
                    Text(
                      'inDrive-style split & submission fee',
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit rules',
                icon: const Icon(Icons.edit_rounded, size: 18, color: AppColors.primary),
                onPressed: _openCommissionSettingsDialog,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primarySurface.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Company ${cfg.companyCommissionPercent.toStringAsFixed(1)}% · Rider ${cfg.riderSharePercent.toStringAsFixed(1)}%',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.primaryDark),
                ),
                const SizedBox(height: 3),
                Text(
                  'Rs. 200 delivery → Company Rs. ${sampleSplit.companyCommission.toStringAsFixed(0)}, Rider Rs. ${sampleSplit.riderEarning.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Submission / Service Fee: ${cfg.submissionFeeLabel} (Rs. 1,000 order → Rs. ${sampleSubFee.toStringAsFixed(2)})',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _openCommissionSettingsDialog,
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Configure', style: TextStyle(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Obx(() => OutlinedButton.icon(
                      onPressed: opsCtrl.syncingCommissions.value
                          ? null
                          : () async {
                              final msg = await opsCtrl.syncPendingCommissions();
                              Get.snackbar('Financial Sync', msg,
                                  backgroundColor: AppColors.primary,
                                  colorText: Colors.white,
                                  snackPosition: SnackPosition.BOTTOM);
                            },
                      icon: opsCtrl.syncingCommissions.value
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.sync_rounded, size: 16),
                      label: const Text('Sync Orders', style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    )),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openCommissionSettingsDialog() => showCommissionSettingsDialog(opsCtrl);

  Widget _trendChartCard(List<ChartPoint> points, int totalOrders, double totalRevenue) {
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const EngagingIconBadge(
                icon: Icons.show_chart_rounded,
                color: AppColors.primary,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _chartRevenueMode ? 'Revenue Trend (PKR)' : 'Orders Activity Trend',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Hover or tap points for daily breakdown · $totalOrders orders total',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  _miniToggleChip('Orders', !_chartRevenueMode, () {
                    setState(() => _chartRevenueMode = false);
                  }),
                  _miniToggleChip('PKR', _chartRevenueMode, () {
                    setState(() => _chartRevenueMode = true);
                  }),
                  const SizedBox(width: 4),
                  for (final d in const [7, 14, 30])
                    _miniToggleChip('${d}D', _chartDays == d, () {
                      setState(() => _chartDays = d);
                    }),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          SmoothAreaChart(
            points: points,
            color: _chartRevenueMode ? AppColors.accent : AppColors.primary,
            height: 215,
            formatValue: (v) => _chartRevenueMode ? _compactNum(v) : v.toStringAsFixed(0),
          ),
        ],
      ),
    );
  }

  Widget _statusBreakdownCard(int total, int live, int delivered, int cancelled) {
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PortalSectionHeader(
            title: 'Order Distribution',
            subtitle: 'Live vs completed vs cancelled',
            icon: Icons.donut_large_rounded,
            color: AppColors.pastelLavenderInk,
          ),
          const SizedBox(height: 18),
          MultiSegmentDonutChart(
            centerValue: '$total',
            centerLabel: 'Total Orders',
            segments: [
              DonutSegment('Delivered', delivered.toDouble(), AppColors.success),
              DonutSegment('Live / Active', live.toDouble(), AppColors.info),
              DonutSegment('Cancelled', cancelled.toDouble(), AppColors.error),
            ],
          ),
        ],
      ),
    );
  }

  Widget _weeklyBarCard(List<ChartPoint> weekly) {
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PortalSectionHeader(
            title: '7-Day Order Volume',
            subtitle: 'Daily order throughput',
            icon: Icons.bar_chart_rounded,
            color: AppColors.catGrocery,
          ),
          const SizedBox(height: 16),
          RoundedBarChart(
            points: weekly,
            color: AppColors.primary,
            height: 170,
          ),
        ],
      ),
    );
  }

  Widget _quickShortcutsCard({
    required int pendingRiders,
    required int pendingVendors,
    required int liveOrders,
    required int openDisputes,
    required void Function(String) openOrders,
    required void Function(String) openDisputes_,
  }) {
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick Controls',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Jump directly to queues & management',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              QuickCircleAction(
                icon: Icons.two_wheeler_rounded,
                label: 'Riders',
                color: AppColors.primary,
                badge: pendingRiders > 0 ? '$pendingRiders' : null,
                onTap: () => setState(() => _tab = 1),
              ),
              QuickCircleAction(
                icon: Icons.storefront_rounded,
                label: 'Vendors',
                color: AppColors.accent,
                badge: pendingVendors > 0 ? '$pendingVendors' : null,
                onTap: () => setState(() => _tab = 2),
              ),
              QuickCircleAction(
                icon: Icons.shopping_bag_rounded,
                label: 'Orders',
                color: AppColors.info,
                badge: liveOrders > 0 ? '$liveOrders' : null,
                onTap: () => openOrders('live'),
              ),
              QuickCircleAction(
                icon: Icons.gavel_rounded,
                label: 'Disputes',
                color: AppColors.error,
                badge: openDisputes > 0 ? '$openDisputes' : null,
                onTap: () => openDisputes_('open'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _healthRingsCard({
    required double fulfillmentRate,
    required double approvalRate,
    required double disputeRate,
    required int delivered,
    required int totalOrders,
    required int approvedPartners,
    required int totalPartners,
    required int resolvedDisputes,
    required int totalDisputes,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            'Performance Rings',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        DonutGaugeCard(
          title: 'Delivery Fulfillment',
          subtitle: '$delivered of $totalOrders orders delivered',
          progress: fulfillmentRate,
          color: AppColors.pastelMintInk,
          tintBackground: AppColors.pastelMint.withValues(alpha: 0.45),
          icon: Icons.verified_rounded,
        ),
        const SizedBox(height: 10),
        DonutGaugeCard(
          title: 'Partner Verification',
          subtitle: '$approvedPartners of $totalPartners riders & vendors approved',
          progress: approvalRate,
          color: AppColors.pastelLavenderInk,
          tintBackground: AppColors.pastelLavender.withValues(alpha: 0.55),
          icon: Icons.badge_rounded,
        ),
        const SizedBox(height: 10),
        DonutGaugeCard(
          title: 'Dispute Resolution',
          subtitle: '$resolvedDisputes of $totalDisputes cases closed',
          progress: disputeRate,
          color: AppColors.pastelSkyInk,
          tintBackground: AppColors.pastelSky.withValues(alpha: 0.55),
          icon: Icons.support_agent_rounded,
        ),
      ],
    );
  }

  Widget _pendingApprovalsCard(List<UserModel> pendingRiders, List<UserModel> pendingVendors) {
    final totalPending = pendingRiders.length + pendingVendors.length;
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const EngagingIconBadge(
                icon: Icons.pending_actions_rounded,
                color: AppColors.warning,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  totalPending == 0 ? 'Awaiting Approval' : 'Awaiting Approval ($totalPending)',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (totalPending == 0)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.pastelMint.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: const [
                  Icon(Icons.check_circle_rounded, color: AppColors.success, size: 22),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'All rider & vendor applications are reviewed.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            ...pendingRiders.map((r) => _pendingCard(r, 'Rider')),
            ...pendingVendors.map((v) => _pendingCard(v, 'Vendor')),
          ],
        ],
      ),
    );
  }

  Widget _pendingCard(UserModel item, String type) {
    final isRider = type == 'Rider';
    final color = isRider ? AppColors.primary : AppColors.accent;
    final icon = isRider ? Icons.two_wheeler_rounded : Icons.storefront_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          EngagingIconBadge(
            icon: icon,
            color: color,
            size: 40,
            iconSize: 19,
            circle: true,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppColors.textPrimary),
                ),
                Text(
                  'New $type · ${item.email}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (!isRider && (item.storeName ?? '').isNotEmpty)
                  Text(
                    'Store: ${item.storeName}',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                Text(
                  item.cnic != null && item.cnic!.isNotEmpty ? 'CNIC: ${item.cnic}' : 'CNIC: not provided',
                  style: TextStyle(
                    color: (item.cnic != null && item.cnic!.isNotEmpty) ? AppColors.textSecondary : AppColors.error,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (isRider)
                  Text(
                    item.hasCnicImages ? 'CNIC photos uploaded' : 'CNIC photos MISSING',
                    style: TextStyle(
                      color: item.hasCnicImages ? AppColors.success : AppColors.error,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _actionBtn(isRider ? 'Review CNIC' : 'Review', AppColors.primary, () => CnicReviewSheet.show(item)),
        ],
      ),
    );
  }

  // ───────────────────────── RIDERS & VENDORS TABS ─────────────────────────

  Widget _ridersTab() {
    return Obx(() {
      final list = adminCtrl.riders.where((u) {
        if (_riderFilter != 'all' && u.verificationStatus != _riderFilter) return false;
        if (_riderQuery.isEmpty) return true;
        return u.name.toLowerCase().contains(_riderQuery) || u.email.toLowerCase().contains(_riderQuery);
      }).toList();

      return Column(
        children: [
          _directoryHeader(
            title: 'Riders Management',
            subtitle: '${adminCtrl.riders.length} registered delivery riders',
            icon: Icons.two_wheeler_rounded,
            color: AppColors.primary,
            hint: 'Search rider name or email...',
            onSearch: (v) => setState(() => _riderQuery = v.trim().toLowerCase()),
            selectedFilter: _riderFilter,
            onFilter: (v) => setState(() => _riderFilter = v),
          ),
          Expanded(
            child: list.isEmpty
                ? _emptyState('No riders match your filter.', Icons.two_wheeler_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                    itemCount: list.length,
                    itemBuilder: (_, i) => _userCard(list[i], isRider: true),
                  ),
          ),
        ],
      );
    });
  }

  Widget _vendorsTab() {
    return Obx(() {
      final list = adminCtrl.vendors.where((u) {
        if (_vendorFilter != 'all' && u.verificationStatus != _vendorFilter) return false;
        if (_vendorQuery.isEmpty) return true;
        return u.name.toLowerCase().contains(_vendorQuery) ||
            u.email.toLowerCase().contains(_vendorQuery) ||
            (u.storeName ?? '').toLowerCase().contains(_vendorQuery);
      }).toList();

      return Column(
        children: [
          _directoryHeader(
            title: 'Vendor Partners',
            subtitle: '${adminCtrl.vendors.length} registered partner stores',
            icon: Icons.storefront_rounded,
            color: AppColors.accent,
            hint: 'Search vendor, store name or email...',
            onSearch: (v) => setState(() => _vendorQuery = v.trim().toLowerCase()),
            selectedFilter: _vendorFilter,
            onFilter: (v) => setState(() => _vendorFilter = v),
          ),
          Expanded(
            child: list.isEmpty
                ? _emptyState('No vendors match your filter.', Icons.store_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                    itemCount: list.length,
                    itemBuilder: (_, i) => _userCard(list[i], isRider: false),
                  ),
          ),
        ],
      );
    });
  }

  Widget _directoryHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required String hint,
    required ValueChanged<String> onSearch,
    required String selectedFilter,
    required ValueChanged<String> onFilter,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalSectionHeader(title: title, subtitle: subtitle, icon: icon, color: color),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: onSearch,
                  decoration: InputDecoration(
                    hintText: hint,
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in const ['all', 'approved', 'pending', 'rejected'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        f[0].toUpperCase() + f.substring(1),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selectedFilter == f ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                      selected: selectedFilter == f,
                      selectedColor: AppColors.primary,
                      backgroundColor: Colors.white,
                      onSelected: (_) => onFilter(f),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _userCard(UserModel item, {required bool isRider}) {
    final statusColor = _statusColor(item.verificationStatus);
    final color = isRider ? AppColors.primary : AppColors.accent;
    final icon = isRider ? Icons.two_wheeler_rounded : Icons.storefront_rounded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PortalSurfaceCard(
        onTap: () => CnicReviewSheet.show(item),
        padding: const EdgeInsets.all(16),
        radius: 18,
        child: Row(
          children: [
            EngagingIconBadge(
              icon: icon,
              color: color,
              size: 46,
              iconSize: 21,
              circle: true,
              cornerIcon: item.verificationStatus == 'approved' ? Icons.verified_rounded : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (item.verificationStatus == 'approved') ...[
                        const SizedBox(width: 5),
                        const Icon(Icons.verified_rounded, size: 15, color: AppColors.info),
                      ],
                    ],
                  ),
                  Text(
                    item.email,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!isRider && (item.storeName ?? '').isNotEmpty)
                    Text(
                      'Store: ${item.storeName}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                StatusPillBadge(label: item.verificationStatus, color: statusColor),
                if (item.accountStatus != 'active') ...[
                  const SizedBox(height: 4),
                  StatusPillBadge(label: item.accountStatus, color: AppColors.error),
                ],
              ],
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.more_vert_rounded, size: 20, color: AppColors.textSecondary),
              tooltip: 'Block / suspend',
              onPressed: () => AdminUserSheet.show(item.id),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── HELPERS ─────────────────────────

  Widget _miniToggleChip(String label, bool active, VoidCallback onTap) =>
      ChartToggleChip(label: label, active: active, onTap: onTap);

  String _compactNum(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
    return v.toStringAsFixed(0);
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'approved':
        return AppColors.success;
      case 'pending':
        return AppColors.warning;
      case 'rejected':
        return AppColors.error;
      default:
        return AppColors.textHint;
    }
  }

  Widget _actionBtn(String label, Color color, VoidCallback onTap) {
    return SizedBox(
      height: 36,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withValues(alpha: 0.12),
          foregroundColor: color,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          minimumSize: Size.zero,
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
        ),
      ),
    );
  }

  Widget _emptyState(String msg, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          EngagingIconBadge(
            icon: icon,
            color: AppColors.primary,
            size: 76,
            iconSize: 34,
            circle: true,
          ),
          const SizedBox(height: 16),
          Text(msg, style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
        ],
      ),
    );
  }
}
