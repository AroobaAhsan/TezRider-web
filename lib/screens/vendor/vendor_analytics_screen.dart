import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../controllers/vendor_controller.dart';
import '../../services/user_lookup.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../../widgets/portal_charts.dart';

class VendorAnalyticsScreen extends StatefulWidget {
  const VendorAnalyticsScreen({super.key});
  @override
  State<VendorAnalyticsScreen> createState() => _VendorAnalyticsScreenState();
}

class _VendorAnalyticsScreenState extends State<VendorAnalyticsScreen> {
  final _supabase = Supabase.instance.client;

  bool _loading = true;
  double _totalRevenue = 0;
  int _totalOrders = 0;
  int _pendingCount = 0;
  int _acceptedCount = 0;
  int _deliveredCount = 0;
  int _cancelledCount = 0;
  List<Map<String, dynamic>> _topProducts = [];
  List<ChartPoint> _dailyRevenue = [];
  List<ChartPoint> _dailyOrders = [];
  int? _vendorId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final rec = await UserLookup.byEmail(user.email!, columns: 'id');
      if (rec == null) return;
      _vendorId = rec['id'];

      List orders;
      try {
        orders = await _supabase
            .from('vendor_orders')
            .select('id, sub_total, status, created_at, orders!vendor_orders_order_id_fkey(order_status)')
            .eq('vendor_id', _vendorId!) as List;
      } catch (_) {
        orders = await _supabase
            .from('vendor_orders')
            .select('id, sub_total, status, created_at')
            .eq('vendor_id', _vendorId!) as List;
      }

      final normalized = orders.map<Map<String, dynamic>>((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        m['status'] = VendorController.resolveEffectiveStatus(m);
        return m;
      }).toList();

      _totalOrders = normalized.length;
      _totalRevenue = normalized
          .where((o) => !VendorController.isFailedStatus('${o['status']}'))
          .fold(0.0, (s, o) => s + ((o['sub_total'] as num?) ?? 0));
      _pendingCount = normalized.where((o) => o['status'] == 'pending' || o['status'] == 'placed' || o['status'] == 'pending_prescription').length;
      _acceptedCount = normalized.where((o) => o['status'] == 'accepted' || o['status'] == 'preparing').length;
      _deliveredCount = normalized.where((o) => o['status'] == 'delivered' || o['status'] == 'completed').length;
      _cancelledCount = normalized.where((o) => VendorController.isFailedStatus('${o['status']}')).length;

      _buildDailySeries(normalized);

      final orderIds = normalized.map((o) => o['id']).toList();
      if (orderIds.isNotEmpty) {
        final items = await _supabase
            .from('order_items')
            .select('product_id, quantity, products(name, image_url, category)')
            .inFilter('vendor_order_id', orderIds) as List;

        final Map<dynamic, Map<String, dynamic>> agg = {};
        for (final item in items) {
          final pid = item['product_id'];
          final qty = (item['quantity'] as num?)?.toInt() ?? 1;
          final prod = item['products'] as Map<String, dynamic>? ?? {};
          if (!agg.containsKey(pid)) {
            agg[pid] = {
              'name': prod['name'] ?? 'Unknown',
              'category': prod['category'] ?? '',
              'total_qty': 0,
            };
          }
          agg[pid]!['total_qty'] = (agg[pid]!['total_qty'] as int) + qty;
        }
        final sorted = agg.values.toList()
          ..sort((a, b) => (b['total_qty'] as int).compareTo(a['total_qty'] as int));
        _topProducts = sorted.take(5).toList();
      }

      if (_totalOrders == 0) _resetEmpty();
    } catch (_) {
      _resetEmpty();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _buildDailySeries(List<dynamic> orders) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final rev = <ChartPoint>[];
    final cnt = <ChartPoint>[];

    for (var i = 6; i >= 0; i--) {
      final d = today.subtract(Duration(days: i));
      final matches = orders.where((o) {
        final dt = DateTime.tryParse('${o['created_at']}')?.toLocal();
        return dt != null && dt.year == d.year && dt.month == d.month && dt.day == d.day;
      }).toList();

      final dayRev = matches
          .where((o) => !VendorController.isFailedStatus('${o['status']}'))
          .fold<double>(0, (s, o) => s + ((o['sub_total'] as num?)?.toDouble() ?? 0));
      final lbl = names[d.weekday - 1];
      rev.add(ChartPoint(lbl, dayRev, tooltip: '$lbl: PKR ${dayRev.toStringAsFixed(0)}'));
      cnt.add(ChartPoint(lbl, matches.length.toDouble(), tooltip: '$lbl: ${matches.length} orders'));
    }
    _dailyRevenue = rev;
    _dailyOrders = cnt;
  }

  void _resetEmpty() {
    _totalRevenue = 0;
    _totalOrders = 0;
    _pendingCount = 0;
    _acceptedCount = 0;
    _deliveredCount = 0;
    _cancelledCount = 0;
    _topProducts = <Map<String, dynamic>>[];
    _buildDailySeries(const []);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final fulfillment = _totalOrders == 0 ? 0.0 : _deliveredCount / _totalOrders;

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Store Analytics',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2))
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _loadData,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_totalOrders == 0)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.bgSection,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.cardBorder),
                            ),
                            child: const Text(
                              'No Data Available — Your store statistics will appear automatically when orders arrive.',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: MetricStatCard(
                                label: 'Total Revenue',
                                value: 'PKR ${_totalRevenue.toStringAsFixed(0)}',
                                icon: Icons.account_balance_wallet_rounded,
                                color: AppColors.success,
                                pillText: 'ALL TIME',
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: MetricStatCard(
                                label: 'Total Orders',
                                value: '$_totalOrders',
                                icon: Icons.shopping_bag_rounded,
                                color: AppColors.primary,
                                sparkline: _dailyOrders.map((e) => e.value).toList(),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: PortalSurfaceCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const PortalSectionHeader(
                                        title: '7-Day Revenue Curve',
                                        subtitle: 'Daily sales performance (PKR)',
                                        icon: Icons.show_chart_rounded,
                                        color: AppColors.primary,
                                      ),
                                      const SizedBox(height: 16),
                                      SmoothAreaChart(points: _dailyRevenue, color: AppColors.primary, height: 210),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  children: [
                                    DonutGaugeCard(
                                      title: 'Fulfillment Rate',
                                      subtitle: '$_deliveredCount of $_totalOrders orders delivered',
                                      progress: fulfillment,
                                      color: AppColors.pastelMintInk,
                                      tintBackground: AppColors.pastelMint.withValues(alpha: 0.45),
                                      icon: Icons.verified_rounded,
                                    ),
                                    const SizedBox(height: 14),
                                    PortalSurfaceCard(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const PortalSectionHeader(
                                            title: '7-Day Orders',
                                            icon: Icons.bar_chart_rounded,
                                            color: AppColors.accent,
                                          ),
                                          const SizedBox(height: 14),
                                          RoundedBarChart(
                                            points: _dailyOrders,
                                            color: AppColors.accent,
                                            height: 150,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        else ...[
                          PortalSurfaceCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const PortalSectionHeader(
                                  title: '7-Day Revenue Curve',
                                  subtitle: 'Daily sales performance (PKR)',
                                  icon: Icons.show_chart_rounded,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(height: 16),
                                SmoothAreaChart(points: _dailyRevenue, color: AppColors.primary, height: 200),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          DonutGaugeCard(
                            title: 'Fulfillment Rate',
                            subtitle: '$_deliveredCount of $_totalOrders orders delivered',
                            progress: fulfillment,
                            color: AppColors.pastelMintInk,
                            tintBackground: AppColors.pastelMint.withValues(alpha: 0.45),
                            icon: Icons.verified_rounded,
                          ),
                        ],
                        const SizedBox(height: 16),
                        PortalSurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const PortalSectionHeader(
                                title: 'Orders by Status',
                                subtitle: 'Breakdown across your order lifecycle',
                                icon: Icons.donut_large_rounded,
                                color: AppColors.pastelLavenderInk,
                              ),
                              const SizedBox(height: 18),
                              MultiSegmentDonutChart(
                                centerValue: '$_totalOrders',
                                centerLabel: 'Orders',
                                segments: [
                                  DonutSegment('Delivered', _deliveredCount.toDouble(), AppColors.success),
                                  DonutSegment('Pending', _pendingCount.toDouble(), AppColors.warning),
                                  DonutSegment('Accepted', _acceptedCount.toDouble(), AppColors.info),
                                  DonutSegment('Cancelled', _cancelledCount.toDouble(), AppColors.error),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_topProducts.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          PortalSurfaceCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const PortalSectionHeader(
                                  title: 'Top Selling Products',
                                  subtitle: 'Most ordered items from your store',
                                  icon: Icons.local_fire_department_rounded,
                                  color: AppColors.accent,
                                ),
                                const SizedBox(height: 16),
                                ..._topProducts.asMap().entries.map((e) {
                                  final i = e.key;
                                  final p = e.value;
                                  final max = (_topProducts.first['total_qty'] as int).toDouble();
                                  final qty = (p['total_qty'] as int).toDouble();
                                  final barColor = [
                                    AppColors.primary,
                                    AppColors.accent,
                                    AppColors.success,
                                    AppColors.pastelLavenderInk,
                                    AppColors.info,
                                  ][i % 5];

                                  return Padding(
                                    padding: EdgeInsets.only(bottom: i < _topProducts.length - 1 ? 14 : 0),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            EngagingIconBadge(
                                              icon: Icons.star_rounded,
                                              color: barColor,
                                              size: 30,
                                              iconSize: 15,
                                              circle: true,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                p['name'] as String,
                                                style: const TextStyle(
                                                  color: AppColors.textPrimary,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13.5,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              '${p['total_qty']} sold',
                                              style: TextStyle(
                                                color: barColor,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(6),
                                          child: LinearProgressIndicator(
                                            value: max > 0 ? qty / max : 0,
                                            minHeight: 7,
                                            backgroundColor: barColor.withValues(alpha: 0.10),
                                            valueColor: AlwaysStoppedAnimation<Color>(barColor),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ],
                        if (_totalOrders == 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: Column(
                                children: const [
                                  EngagingIconBadge(
                                    icon: Icons.analytics_outlined,
                                    color: AppColors.primary,
                                    size: 72,
                                    iconSize: 34,
                                    circle: true,
                                  ),
                                  SizedBox(height: 14),
                                  Text(
                                    'No order data yet',
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Graphs and statistics will populate once you receive orders.',
                                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
