import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../services/payout_account_service.dart';
import '../../services/vendor_finance_live.dart';
import '../../services/vendor_finance_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../controllers/admin_ops_controller.dart';
import '../widgets/admin_common.dart';
import '../widgets/payout_account_box.dart';
import '../../widgets/vendor_finance_widgets.dart';

class AdminVendorFinanceTab extends StatefulWidget {
  const AdminVendorFinanceTab({super.key});
  @override
  State<AdminVendorFinanceTab> createState() => _AdminVendorFinanceTabState();
}

class _AdminVendorFinanceTabState extends State<AdminVendorFinanceTab> {
  final AdminOpsController ops = Get.find<AdminOpsController>();

  bool _loading = true;
  bool _busy = false;
  String? _error;
  AdminVendorFinance _fin = const AdminVendorFinance(0, []);
  List<VendorPayout> _payouts = [];
  Map<String, PayoutAccount> _accounts = {};
  String _period = 'all';
  String _payoutFilter = 'open';
  String _query = '';
  VendorFinanceLive? _live;

  @override
  void initState() {
    super.initState();
    _load();
    _live = VendorFinanceLive(
      onChange: _silentReload,
      tables: const {
        ...VendorFinanceLive.vendorTables,
        'vendor_payout_accounts': null,
      },
    )..start();
  }

  @override
  void dispose() {
    _live?.stop();
    super.dispose();
  }

  Future<void> _silentReload() async {
    if (_loading || _busy || !mounted) return;
    try {
      final (from, to) = _range;
      final fin = await VendorFinanceService.adminSummary(from: from, to: to);
      final payouts = await VendorFinanceService.payouts();
      final accounts = await PayoutAccountService.loadAll(vendors: true);
      if (!mounted) return;
      setState(() {
        _fin = fin;
        _payouts = payouts;
        _accounts = accounts;
        _error = null;
      });
    } catch (_) {}
  }

  (DateTime?, DateTime?) get _range {
    final now = DateTime.now();
    switch (_period) {
      case 'month':
        return (DateTime(now.year, now.month), null);
      case '30d':
        return (DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29)), null);
      case '90d':
        return (DateTime(now.year, now.month, now.day).subtract(const Duration(days: 89)), null);
      default:
        return (null, null);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (from, to) = _range;
      final fin = await VendorFinanceService.adminSummary(from: from, to: to);
      final payouts = await VendorFinanceService.payouts();
      _fin = fin;
      _payouts = payouts;
      _accounts = await PayoutAccountService.loadAll(vendors: true);
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _act(Future<FinanceResult> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await f();
      adminSnack(r.message.isEmpty ? (r.ok ? 'Saved.' : 'Action failed.') : r.message, error: !r.ok);
      if (r.ok) await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<VendorFinanceRow> get _vendorRows {
    final byId = {for (final v in _fin.vendors) v.vendorUserId: v};
    for (final u in ops.allUsers.where((u) => u.role == 'vendor')) {
      byId.putIfAbsent(
        u.id,
        () => VendorFinanceRow(
          vendorUserId: u.id,
          vendorName: u.name,
          storeName: (ops.stores[u.id]?['store_name'] ?? u.storeName ?? '').toString(),
          commissionRate: _fin.defaultPercent,
          hasOverride: false,
          totals: const VendorFinanceTotals(),
        ),
      );
    }
    final q = _query.trim().toLowerCase();
    final list = byId.values
        .where((v) =>
            q.isEmpty ||
            v.displayName.toLowerCase().contains(q) ||
            v.vendorName.toLowerCase().contains(q) ||
            v.vendorUserId == q)
        .toList();
    list.sort((a, b) {
      final c = b.totals.unpaid.compareTo(a.totals.unpaid);
      return c != 0 ? c : b.totals.gross.compareTo(a.totals.gross);
    });
    return list;
  }

  String _vendorName(String id) {
    for (final v in _fin.vendors) {
      if (v.vendorUserId == id) return v.displayName;
    }
    final u = ops.userById(id);
    final store = (ops.stores[id]?['store_name'] ?? '').toString();
    if (store.isNotEmpty) return store;
    return u?.name ?? 'Vendor #$id';
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.account_balance_outlined, size: 44, color: AppColors.textHint),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 14),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ]),
        ),
      );
    }

    final t = _fin.totals;
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      child: ListView(
        padding: EdgeInsets.fromLTRB(wide ? 20 : 16, wide ? 12 : 16, wide ? 20 : 16, 48),
        children: [
          _header(),
          const SizedBox(height: 14),
          _rateCard(),
          const SizedBox(height: 14),
          _kpis(t, wide),
          if (t.reversedAfterPaid > 0) ...[
            const SizedBox(height: 12),
            _warning(
              '${fmtRs(t.reversedAfterPaid)} was already paid out for orders that were later '
              'cancelled or refunded. Recover or adjust this with the vendor manually.',
            ),
          ],
          if (t.manualPaid > 0) ...[
            const SizedBox(height: 12),
            _info(
              '${t.manualCount} manual payout record(s) totalling ${fmtRs(t.manualPaid)} exist from before '
              'this ledger. They are not linked to orders, so reconcile them with the vendors before paying again.',
            ),
          ],
          const SizedBox(height: 20),
          _vendorsSection(wide),
          const SizedBox(height: 20),
          _payoutsSection(),
          const SizedBox(height: 12),
          const Text(
            'No money is transferred by this portal. Send the payment through your bank or wallet, '
            'then mark the payout Completed with its transaction reference.',
            style: TextStyle(fontSize: 11, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        const Expanded(
          child: PortalSectionHeader(
            title: 'Vendor Finance',
            subtitle: 'Commission, vendor earnings and payouts',
            icon: Icons.account_balance_rounded,
            color: AppColors.primary,
          ),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _busy ? null : _load,
          icon: const Icon(Icons.refresh_rounded, color: AppColors.primary),
        ),
      ],
    );
  }

  Widget _rateCard() {
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Wrap(
        spacing: 14,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EngagingIconBadge(icon: Icons.percent_rounded, color: AppColors.primary, size: 42, iconSize: 20),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Platform commission: ${fmtPct(_fin.defaultPercent)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      Text(
                        () {
                          final s = computeVendorCommission(1000, _fin.defaultPercent);
                          return 'Rs. 1,000 sale → platform ${fmtRs(s.commission)}, vendor ${fmtRs(s.net)}. '
                              'A rate change applies to orders delivered after it; past records keep their rate.';
                        }(),
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              adminActionButton('Change rate', AppColors.primary, _busy ? () {} : _editDefaultRate,
                  icon: Icons.edit_rounded),
              adminActionButton('Reconcile', AppColors.info, _busy ? () {} : _reconcile, icon: Icons.sync_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kpis(VendorFinanceTotals t, bool wide) {
    final cards = <Widget>[
      MetricStatCard(label: 'Vendor Sales', value: fmtRs(t.gross), icon: Icons.storefront_rounded,
          color: AppColors.primary, pillText: '${t.orders} ORDERS'),
      MetricStatCard(label: 'Platform Commission', value: fmtRs(t.commission), icon: Icons.account_balance_rounded,
          color: AppColors.pastelLavenderInk),
      MetricStatCard(label: 'Vendor Net Earnings', value: fmtRs(t.net), icon: Icons.payments_rounded,
          color: AppColors.success),
      MetricStatCard(label: 'Payable (unpaid)', value: fmtRs(t.unpaid), icon: Icons.pending_actions_rounded,
          color: AppColors.warning, pillText: 'DUE'),
      MetricStatCard(label: 'Payouts in Process', value: fmtRs(t.inProcess), icon: Icons.timelapse_rounded,
          color: AppColors.info),
      MetricStatCard(label: 'Paid to Vendors', value: fmtRs(t.paid), icon: Icons.verified_rounded,
          color: AppColors.success, pillText: 'CONFIRMED'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        adminFilterChips<String>(
          values: const ['all', 'month', '30d', '90d'],
          selected: _period,
          label: (v) => const {'all': 'All time', 'month': 'This month', '30d': 'Last 30 days', '90d': 'Last 90 days'}[v]!,
          onTap: (v) {
            setState(() => _period = v);
            _load();
          },
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          const gap = 12.0;
          final cols = c.maxWidth >= 1100 ? 6 : (c.maxWidth >= 640 ? 3 : 2);
          final w = (c.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: cards.map((e) => SizedBox(width: w, child: e)).toList(),
          );
        }),
      ],
    );
  }

  Widget _warning(String text) => _banner(text, AppColors.error, Icons.warning_amber_rounded);
  Widget _info(String text) => _banner(text, AppColors.info, Icons.info_outline_rounded);

  Widget _banner(String text, Color color, IconData icon) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, color: color, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  Widget _vendorsSection(bool wide) {
    final rows = _vendorRows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PortalSectionHeader(
          title: 'Vendors',
          subtitle: 'Sales, commission and payable amount per vendor',
          icon: Icons.storefront_rounded,
          color: AppColors.roleVendor,
        ),
        const SizedBox(height: 10),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Search vendor or store',
            prefixIcon: Icon(Icons.search_rounded),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          const PortalSurfaceCard(
            child: Center(child: Text('No vendors found.', style: TextStyle(color: AppColors.textSecondary))),
          )
        else
          ...rows.map((v) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _vendorCard(v, wide))),
      ],
    );
  }

  Widget _vendorCard(VendorFinanceRow v, bool wide) {
    final t = v.totals;
    Widget fig(String label, String value, [Color? color]) => SizedBox(
          width: wide ? 140 : 132,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
              const SizedBox(height: 2),
              Text(value,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: color ?? AppColors.textPrimary)),
            ],
          ),
        );

    return PortalSurfaceCard(
      padding: const EdgeInsets.all(16),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const EngagingIconBadge(icon: Icons.storefront_rounded, color: AppColors.roleVendor, size: 38, iconSize: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text('ID ${v.vendorUserId}${v.vendorName.isNotEmpty && v.vendorName != v.displayName ? ' · ${v.vendorName}' : ''}',
                        style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                  ],
                ),
              ),
              adminPill(
                '${fmtPct(v.commissionRate)} ${v.hasOverride ? 'CUSTOM' : 'DEFAULT'}',
                v.hasOverride ? AppColors.pastelLavenderInk : AppColors.primary,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              fig('Sales (${t.orders})', fmtRs(t.gross)),
              fig('Commission', fmtRs(t.commission), AppColors.pastelLavenderInk),
              fig('Net earnings', fmtRs(t.net), AppColors.success),
              fig('Payable now', fmtRs(t.unpaid), t.unpaid > 0 ? AppColors.warning : null),
              fig('In process', fmtRs(t.inProcess), AppColors.info),
              fig('Paid', fmtRs(t.paid), AppColors.success),
            ],
          ),
          if (t.reversedOrders > 0 || t.manualPaid > 0) ...[
            const SizedBox(height: 8),
            Text(
              [
                if (t.reversedOrders > 0) '${t.reversedOrders} reversed order(s)',
                if (t.reversedAfterPaid > 0) '${fmtRs(t.reversedAfterPaid)} reversed after payout',
                if (t.manualPaid > 0) '${fmtRs(t.manualPaid)} in manual payout records',
              ].join(' · '),
              style: const TextStyle(fontSize: 11, color: AppColors.error),
            ),
          ],
          const SizedBox(height: 12),
          PayoutAccountBox(
            account: _accounts[v.vendorUserId],
            onVerify: () => _reviewAccount(v.vendorUserId, true),
            onReject: () => _reviewAccount(v.vendorUserId, false),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (t.unpaid > 0)
                adminActionButton('Create payout', AppColors.success, () => _createPayout(v),
                    icon: Icons.outbox_rounded),
              adminActionButton('Set rate', AppColors.primary, () => _editVendorRate(v), icon: Icons.percent_rounded),
              adminActionButton('History', AppColors.info, () => _openVendorHistory(v), icon: Icons.history_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _payoutsSection() {
    final list = _payouts.where((p) {
      switch (_payoutFilter) {
        case 'open':
          return p.isOpen;
        case 'completed':
          return p.status == 'completed';
        case 'failed':
          return p.status == 'failed' || p.status == 'cancelled';
        default:
          return true;
      }
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PortalSectionHeader(
          title: 'Payouts',
          subtitle: 'Pending, processing and completed vendor payments',
          icon: Icons.outbox_rounded,
          color: AppColors.success,
        ),
        const SizedBox(height: 10),
        adminFilterChips<String>(
          values: const ['open', 'completed', 'failed', 'all'],
          selected: _payoutFilter,
          label: (v) => const {
            'open': 'Pending / processing',
            'completed': 'Completed',
            'failed': 'Failed / cancelled',
            'all': 'All',
          }[v]!,
          onTap: (v) => setState(() => _payoutFilter = v),
        ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          const PortalSurfaceCard(
            child: Center(child: Text('No payouts in this view.', style: TextStyle(color: AppColors.textSecondary))),
          )
        else
          ...list.map((p) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _payoutCard(p))),
      ],
    );
  }

  Widget _payoutCard(VendorPayout p, {bool showVendor = true, bool actions = true}) {
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payout #${p.id}${showVendor ? ' · ${_vendorName(p.vendorUserId)}' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [
                        adminDate(p.createdAt),
                        if (p.method.isNotEmpty) p.method,
                        if (!p.isManual) '${p.entryCount} order(s)',
                        if (p.isManual) 'manual record',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(fmtRs(p.amount), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  const SizedBox(height: 4),
                  adminPill(p.status.toUpperCase(), payoutStatusColor(p.status)),
                ],
              ),
            ],
          ),
          if (!p.isManual && p.gross > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Sales ${fmtRs(p.gross)} − commission ${fmtRs(p.commission)} = ${fmtRs(p.amount)}',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ),
          if ((p.reference ?? '').isNotEmpty)
            Text('Ref: ${p.reference}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          if ((p.failureReason ?? '').isNotEmpty)
            Text('Reason: ${p.failureReason}', style: const TextStyle(fontSize: 11.5, color: AppColors.error)),
          if ((p.note ?? '').isNotEmpty)
            Text('Note: ${p.note}', style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          if (actions && p.isOpen) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (p.status == 'pending')
                  adminActionButton('Mark processing', AppColors.info,
                      () => _act(() => VendorFinanceService.updatePayoutStatus(payoutId: p.id, status: 'processing')),
                      icon: Icons.timelapse_rounded),
                adminActionButton('Mark completed', AppColors.success, () => _completePayout(p),
                    icon: Icons.check_circle_rounded),
                adminActionButton('Failed', AppColors.error, () => _closePayout(p, 'failed'),
                    icon: Icons.error_outline_rounded),
                adminActionButton('Cancel', AppColors.textSecondary, () => _closePayout(p, 'cancelled'),
                    icon: Icons.close_rounded),
              ],
            ),
          ],
          if (actions && !p.isManual)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _openPayoutOrders(p),
                child: const Text('View orders', style: TextStyle(fontSize: 12)),
              ),
            ),
        ],
      ),
    );
  }

  Future<double?> _askPercent({required String title, required String message, double? initial, bool allowClear = false}) {
    final c = TextEditingController(text: initial == null ? '' : initial.toStringAsFixed(initial.truncateToDouble() == initial ? 0 : 2));
    return Get.dialog<double>(StatefulBuilder(builder: (ctx, setS) {
      final val = double.tryParse(c.text.trim());
      final valid = val != null && val >= 0 && val <= 100;
      final split = valid ? computeVendorCommission(1000, val) : null;
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setS(() {}),
              decoration: InputDecoration(
                labelText: 'Commission %',
                suffixText: '%',
                errorText: c.text.isEmpty || valid ? null : 'Enter a value from 0 to 100',
              ),
            ),
            if (split != null) ...[
              const SizedBox(height: 10),
              Text(
                'Rs. 1,000 sale → platform ${fmtRs(split.commission)}, vendor receives ${fmtRs(split.net)}',
                style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          if (allowClear)
            TextButton(
              onPressed: () => Get.back(result: -1.0),
              child: const Text('Use default', style: TextStyle(color: AppColors.warning)),
            ),
          ElevatedButton(
            onPressed: valid ? () => Get.back(result: val) : null,
            child: const Text('Save'),
          ),
        ],
      );
    }));
  }

  Future<void> _editDefaultRate() async {
    final v = await _askPercent(
      title: 'Platform commission',
      message: 'Default % the platform keeps from each vendor sale. Vendors with a custom rate are not affected.',
      initial: _fin.defaultPercent,
    );
    if (v == null) return;
    await _act(() => VendorFinanceService.setDefaultRate(v));
  }

  Future<void> _editVendorRate(VendorFinanceRow row) async {
    final v = await _askPercent(
      title: 'Commission for ${row.displayName}',
      message: 'Custom rate for this vendor only. "Use default" returns them to the platform rate '
          '(${fmtPct(_fin.defaultPercent)}).',
      initial: row.hasOverride ? row.commissionRate : null,
      allowClear: row.hasOverride,
    );
    if (v == null) return;
    await _act(() => VendorFinanceService.setVendorRate(row.vendorUserId, v < 0 ? null : v));
  }

  Future<void> _reconcile() async {
    final ok = await Get.dialog<bool>(AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Text('Reconcile vendor earnings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      content: Text(
        'Creates earning records for delivered orders that do not have one yet and reverses '
        'records for orders that were cancelled, refunded or failed.\n\n'
        'New records use the CURRENT rate (default ${fmtPct(_fin.defaultPercent)} or the vendor\'s custom rate). '
        'Existing records are never recalculated.',
        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
        ElevatedButton(onPressed: () => Get.back(result: true), child: const Text('Reconcile')),
      ],
    ));
    if (ok == true) await _act(VendorFinanceService.reconcile);
  }

  Future<void> _createPayout(VendorFinanceRow row) async {
    const methods = ['Bank transfer', 'JazzCash', 'Easypaisa', 'Cash', 'Other'];
    final account = _accounts[row.vendorUserId];
    String method = account?.payoutMethodOption ?? methods.first;
    if (!methods.contains(method)) method = methods.first;
    final note = TextEditingController();
    final key = '${row.vendorUserId}-${DateTime.now().microsecondsSinceEpoch}';
    final ok = await Get.dialog<bool>(StatefulBuilder(builder: (ctx, setS) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Payout to ${row.displayName}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'All unpaid earnings (${fmtRs(row.totals.unpaid)}) will be grouped into one payout with status '
              '"pending". The exact amount is calculated by the server.',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            const Text('Send the money to:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            PayoutAccountBox(account: account, compact: true),
            if (account != null && !account.isVerified)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('This account is not verified yet. Check the number before sending money.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.warning, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: method,
              decoration: const InputDecoration(labelText: 'Payment method'),
              items: methods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
              onChanged: (v) => setS(() => method = v ?? method),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Note (visible to the vendor, optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Get.back(result: true), child: const Text('Create payout')),
        ],
      );
    }));
    if (ok != true) return;
    await _act(() => VendorFinanceService.createPayout(
          vendorUserId: row.vendorUserId,
          method: method,
          note: note.text.trim().isEmpty ? null : note.text.trim(),
          idempotencyKey: key,
        ));
  }

  Future<void> _reviewAccount(String userId, bool approve) async {
    String? reason;
    if (!approve) {
      reason = await askReason(
        title: 'Reject payout account',
        message: 'The vendor will be asked to correct their JazzCash / Easypaisa / bank details.',
        confirmLabel: 'Reject',
        color: AppColors.error,
      );
      if (reason == null) return;
    }
    await _act(() async {
      final (ok, msg) = await PayoutAccountService.review(userId, approve: approve, reason: reason);
      return FinanceResult(ok, msg);
    });
  }

  Future<void> _completePayout(VendorPayout p) async {
    final ref = TextEditingController(text: p.reference ?? '');
    final ok = await Get.dialog<bool>(StatefulBuilder(builder: (ctx, setS) {
      final valid = ref.text.trim().length >= 3;
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Confirm payout #${p.id}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Only confirm after ${fmtRs(p.amount)} has actually reached ${_vendorName(p.vendorUserId)}. '
              'Completed payouts cannot be changed.',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            PayoutAccountBox(account: _accounts[p.vendorUserId], compact: true),
            const SizedBox(height: 12),
            TextField(
              controller: ref,
              autofocus: true,
              onChanged: (_) => setS(() {}),
              decoration: const InputDecoration(labelText: 'Bank / wallet transaction reference'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: valid ? () => Get.back(result: true) : null,
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
            child: const Text('Mark completed'),
          ),
        ],
      );
    }));
    if (ok != true) return;
    await _act(() => VendorFinanceService.updatePayoutStatus(
          payoutId: p.id,
          status: 'completed',
          reference: ref.text.trim(),
        ));
  }

  Future<void> _closePayout(VendorPayout p, String status) async {
    final reason = await askReason(
      title: status == 'failed' ? 'Payout failed' : 'Cancel payout',
      message: 'The ${p.entryCount} order(s) in this payout will become payable again.',
      confirmLabel: status == 'failed' ? 'Mark failed' : 'Cancel payout',
      color: AppColors.error,
    );
    if (reason == null) return;
    await _act(() => VendorFinanceService.updatePayoutStatus(payoutId: p.id, status: status, note: reason));
  }

  Future<void> _openVendorHistory(VendorFinanceRow row) async {
    await Get.bottomSheet(
      _FutureSheet(
        title: row.displayName,
        subtitle: 'Earnings and payout history',
        load: () async {
          final ledger = await VendorFinanceService.ledger(vendorUserId: row.vendorUserId);
          final payouts = _payouts.where((p) => p.vendorUserId == row.vendorUserId).toList();
          return [
            const _SheetHeading('Payouts'),
            if (payouts.isEmpty) const _SheetEmpty('No payouts yet.'),
            ...payouts.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _payoutCard(p, showVendor: false, actions: false),
                )),
            const SizedBox(height: 10),
            const _SheetHeading('Order earnings'),
            if (ledger.isEmpty) const _SheetEmpty('No earning records yet. Delivered orders appear here.'),
            ...ledger.map((e) => LedgerEntryTile(entry: e)),
          ];
        },
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  Future<void> _openPayoutOrders(VendorPayout p) async {
    await Get.bottomSheet(
      _FutureSheet(
        title: 'Payout #${p.id}',
        subtitle: '${_vendorName(p.vendorUserId)} · ${p.status}',
        load: () async {
          final ledger = await VendorFinanceService.ledger(payoutId: p.id);
          if (ledger.isEmpty && (p.status == 'failed' || p.status == 'cancelled')) {
            return [
              const _SheetEmpty('The orders of this payout were released and can be paid again.'),
            ];
          }
          return [
            _SheetHeading('${ledger.length} order(s) · ${fmtRs(p.amount)}'),
            ...ledger.map((e) => LedgerEntryTile(entry: e)),
          ];
        },
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }
}

class _SheetHeading extends StatelessWidget {
  final String text;
  const _SheetHeading(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      );
}

class _SheetEmpty extends StatelessWidget {
  final String text;
  const _SheetEmpty(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text, style: const TextStyle(color: AppColors.textHint, fontSize: 12)),
      );
}

class _FutureSheet extends StatelessWidget {
  final String title, subtitle;
  final Future<List<Widget>> Function() load;
  const _FutureSheet({required this.title, required this.subtitle, required this.load});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Widget>>(
      future: load(),
      builder: (context, snap) {
        return AdminSheet(children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          const SizedBox(height: 14),
          if (snap.connectionState != ConnectionState.done)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2)),
            )
          else if (snap.hasError)
            Text('${snap.error}', style: const TextStyle(color: AppColors.error))
          else
            ...snap.data!,
        ]);
      },
    );
  }
}
