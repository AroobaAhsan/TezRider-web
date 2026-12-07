import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../services/payout_account_service.dart';
import '../../services/rider_finance_service.dart';
import '../../services/vendor_finance_live.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../../widgets/vendor_finance_widgets.dart';
import '../controllers/admin_ops_controller.dart';
import '../widgets/admin_common.dart';
import '../widgets/payout_account_box.dart';
import '../widgets/commission_settings_dialog.dart';

class AdminRiderFinanceTab extends StatefulWidget {
  const AdminRiderFinanceTab({super.key});
  @override
  State<AdminRiderFinanceTab> createState() => _AdminRiderFinanceTabState();
}

class _AdminRiderFinanceTabState extends State<AdminRiderFinanceTab> {
  final AdminOpsController ops = Get.find<AdminOpsController>();

  bool _loading = true;
  bool _busy = false;
  String? _error;
  AdminRiderFinance _fin = const AdminRiderFinance(10, []);
  List<RiderPayout> _payouts = [];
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
        'rider_payouts': null,
        'rider_cod_settlements': null,
        'rider_payout_accounts': null,
        'app_settings': null,
      },
    )..start();
  }

  @override
  void dispose() {
    _live?.stop();
    super.dispose();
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

  Future<void> _fetch() async {
    final (from, to) = _range;
    final fin = await RiderFinanceService.adminSummary(from: from, to: to);
    final payouts = await RiderFinanceService.payouts();
    _fin = fin;
    _payouts = payouts;
    _accounts = await PayoutAccountService.loadAll(vendors: false);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _fetch();
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _silentReload() async {
    if (_loading || _busy || !mounted) return;
    try {
      await _fetch();
      if (mounted) setState(() => _error = null);
    } catch (_) {}
  }

  Future<void> _act(Future<RiderFinanceResult> Function() f) async {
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

  List<RiderFinanceRow> get _rows {
    final byId = {for (final r in _fin.riders) r.riderUserId: r};
    for (final u in ops.allUsers.where((u) => u.role == 'rider')) {
      byId.putIfAbsent(u.id, () => RiderFinanceRow(riderUserId: u.id, name: u.name));
    }
    final q = _query.trim().toLowerCase();
    final list = byId.values
        .where((r) =>
            q.isEmpty || r.displayName.toLowerCase().contains(q) || r.phone.contains(q) || r.riderUserId == q)
        .toList();
    list.sort((a, b) {
      final c = (b.unpaid + b.codDue).compareTo(a.unpaid + a.codDue);
      return c != 0 ? c : b.orders.compareTo(a.orders);
    });
    return list;
  }

  String _riderName(String id) {
    for (final r in _fin.riders) {
      if (r.riderUserId == id) return r.displayName;
    }
    return ops.userById(id)?.name ?? 'Rider #$id';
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
            const Icon(Icons.two_wheeler_rounded, size: 44, color: AppColors.textHint),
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
          _rateCard(),
          const SizedBox(height: 14),
          _kpis(t),
          const SizedBox(height: 20),
          _ridersSection(wide),
          const SizedBox(height: 20),
          _payoutsSection(),
          const SizedBox(height: 12),
          const Text(
            'COD orders: the rider keeps their earning from the cash collected and hands the rest to TezRider '
            '("COD cash due"). Online-paid orders: TezRider pays the rider through a payout. '
            'No money is transferred by this portal; mark a payout Completed only after sending it.',
            style: TextStyle(fontSize: 11, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }

  Widget _rateCard() {
    final pct = _fin.commissionPercent;
    final comm = (200 * pct / 100);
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
                const EngagingIconBadge(icon: Icons.percent_rounded, color: AppColors.roleRider, size: 42, iconSize: 20),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Rider commission: ${fmtPct(pct)} of delivery charge',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(
                        'Rs. 200 delivery → TezRider ${fmtRs(comm)}, rider ${fmtRs(200 - comm)}. '
                        'A change applies to orders delivered after it; delivered orders keep their amounts.',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          adminActionButton('Change rate', AppColors.primary, _busy ? () {} : _changeRate, icon: Icons.edit_rounded),
        ],
      ),
    );
  }

  Future<void> _changeRate() async {
    await showCommissionSettingsDialog(ops);
    await _load();
  }

  Widget _kpis(RiderFinanceRow t) {
    final cards = <Widget>[
      MetricStatCard(label: 'Delivery Charges', value: fmtRs(t.gross), icon: Icons.two_wheeler_rounded,
          color: AppColors.primary, pillText: '${t.orders} ORDERS'),
      MetricStatCard(label: 'TezRider Commission', value: fmtRs(t.commission), icon: Icons.account_balance_rounded,
          color: AppColors.pastelLavenderInk),
      MetricStatCard(label: 'Rider Net Earnings', value: fmtRs(t.net), icon: Icons.payments_rounded,
          color: AppColors.success),
      MetricStatCard(label: 'Payable (unpaid)', value: fmtRs(t.unpaid), icon: Icons.pending_actions_rounded,
          color: AppColors.warning, pillText: 'DUE'),
      MetricStatCard(label: 'Payouts in Process', value: fmtRs(t.inProcess), icon: Icons.timelapse_rounded,
          color: AppColors.info),
      MetricStatCard(label: 'Paid to Riders', value: fmtRs(t.paid), icon: Icons.verified_rounded,
          color: AppColors.success, pillText: 'INCL. COD'),
      MetricStatCard(label: 'COD Cash Due', value: fmtRs(t.codDue), icon: Icons.money_rounded,
          color: AppColors.error, pillText: 'TO COLLECT'),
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
          final cols = c.maxWidth >= 1100 ? 4 : (c.maxWidth >= 640 ? 3 : 2);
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

  Widget _ridersSection(bool wide) {
    final rows = _rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PortalSectionHeader(
          title: 'Riders',
          subtitle: 'Deliveries, commission, payable amount and COD cash per rider',
          icon: Icons.two_wheeler_rounded,
          color: AppColors.roleRider,
        ),
        const SizedBox(height: 10),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Search rider name, phone or ID',
            prefixIcon: Icon(Icons.search_rounded),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          const PortalSurfaceCard(
            child: Center(child: Text('No riders found.', style: TextStyle(color: AppColors.textSecondary))),
          )
        else
          ...rows.map((r) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _riderCard(r, wide))),
      ],
    );
  }

  Widget _riderCard(RiderFinanceRow r, bool wide) {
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
              const EngagingIconBadge(icon: Icons.two_wheeler_rounded, color: AppColors.roleRider, size: 38, iconSize: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text('ID ${r.riderUserId}${r.phone.isNotEmpty ? ' · ${r.phone}' : ''}',
                        style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                  ],
                ),
              ),
              adminPill('${r.codOrders} COD · ${r.onlineOrders} ONLINE', AppColors.roleRider),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              fig('Deliveries (${r.orders})', fmtRs(r.gross)),
              fig('Commission', fmtRs(r.commission), AppColors.pastelLavenderInk),
              fig('Net earnings', fmtRs(r.net), AppColors.success),
              fig('Payable now', fmtRs(r.unpaid), r.unpaid > 0 ? AppColors.warning : null),
              fig('In process', fmtRs(r.inProcess), AppColors.info),
              fig('Paid', fmtRs(r.paid), AppColors.success),
              fig('COD cash due', fmtRs(r.codDue), r.codDue > 0 ? AppColors.error : null),
            ],
          ),
          if (r.codKept > 0 || r.codSettled > 0) ...[
            const SizedBox(height: 8),
            Text(
              [
                if (r.codKept > 0) 'Paid includes ${fmtRs(r.codKept)} kept from COD cash',
                if (r.codSettled > 0) '${fmtRs(r.codSettled)} COD cash already handed over',
              ].join(' · '),
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: 12),
          PayoutAccountBox(
            account: _accounts[r.riderUserId],
            onVerify: () => _reviewAccount(r.riderUserId, true),
            onReject: () => _reviewAccount(r.riderUserId, false),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (r.unpaid > 0)
                adminActionButton('Create payout', AppColors.success, () => _createPayout(r), icon: Icons.outbox_rounded),
              if (r.codDue > 0)
                adminActionButton('Record COD cash', AppColors.warning, () => _recordCod(r), icon: Icons.money_rounded),
              adminActionButton('History', AppColors.info, () => _openHistory(r), icon: Icons.history_rounded),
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
          title: 'Rider Payouts',
          subtitle: 'Pending, processing and completed rider payments',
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

  Widget _payoutCard(RiderPayout p, {bool showRider = true, bool actions = true}) {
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
                    Text('Payout #${p.id}${showRider ? ' · ${_riderName(p.riderUserId)}' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text(
                      [adminDate(p.createdAt), if (p.method.isNotEmpty) p.method, '${p.entryCount} order(s)'].join(' · '),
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
          if (p.gross > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Delivery ${fmtRs(p.gross)} − commission ${fmtRs(p.commission)} = ${fmtRs(p.amount)}',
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
                      () => _act(() => RiderFinanceService.updatePayoutStatus(payoutId: p.id, status: 'processing')),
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
          if (actions)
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

  Future<void> _createPayout(RiderFinanceRow r) async {
    const methods = ['Bank transfer', 'JazzCash', 'Easypaisa', 'Cash', 'Other'];
    final account = _accounts[r.riderUserId];
    String method = account?.payoutMethodOption ?? methods.first;
    if (!methods.contains(method)) method = methods.first;
    final note = TextEditingController();
    final key = 'rider-${r.riderUserId}-${DateTime.now().microsecondsSinceEpoch}';
    final ok = await Get.dialog<bool>(StatefulBuilder(builder: (ctx, setS) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Payout to ${r.displayName}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'All unpaid online-order earnings (${fmtRs(r.unpaid)}) will be grouped into one payout with status '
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
              decoration: const InputDecoration(labelText: 'Note (visible to the rider, optional)'),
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
    await _act(() => RiderFinanceService.createPayout(
          riderUserId: r.riderUserId,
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
        message: 'The rider will be asked to correct their JazzCash / Easypaisa / bank details.',
        confirmLabel: 'Reject',
        color: AppColors.error,
      );
      if (reason == null) return;
    }
    await _act(() async {
      final (ok, msg) = await PayoutAccountService.review(userId, approve: approve, reason: reason);
      return RiderFinanceResult(ok, msg);
    });
  }

  Future<void> _completePayout(RiderPayout p) async {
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
              'Only confirm after ${fmtRs(p.amount)} has reached ${_riderName(p.riderUserId)}. '
              'Completed payouts cannot be changed.',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            PayoutAccountBox(account: _accounts[p.riderUserId], compact: true),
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
    await _act(() => RiderFinanceService.updatePayoutStatus(payoutId: p.id, status: 'completed', reference: ref.text.trim()));
  }

  Future<void> _closePayout(RiderPayout p, String status) async {
    final reason = await askReason(
      title: status == 'failed' ? 'Payout failed' : 'Cancel payout',
      message: 'The ${p.entryCount} order(s) in this payout will become payable again.',
      confirmLabel: status == 'failed' ? 'Mark failed' : 'Cancel payout',
      color: AppColors.error,
    );
    if (reason == null) return;
    await _act(() => RiderFinanceService.updatePayoutStatus(payoutId: p.id, status: status, note: reason));
  }

  Future<void> _recordCod(RiderFinanceRow r) async {
    final amount = TextEditingController(text: r.codDue.toStringAsFixed(r.codDue.truncateToDouble() == r.codDue ? 0 : 2));
    final ref = TextEditingController();
    const methods = ['cash', 'bank transfer', 'JazzCash', 'Easypaisa'];
    String method = methods.first;
    final ok = await Get.dialog<bool>(StatefulBuilder(builder: (ctx, setS) {
      final v = double.tryParse(amount.text.trim());
      final valid = v != null && v > 0;
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('COD cash from ${r.displayName}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cash still with the rider: ${fmtRs(r.codDue)}. Record what you received.',
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setS(() {}),
              decoration: const InputDecoration(labelText: 'Amount received (Rs.)'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: method,
              decoration: const InputDecoration(labelText: 'Received via'),
              items: methods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
              onChanged: (x) => setS(() => method = x ?? method),
            ),
            const SizedBox(height: 10),
            TextField(controller: ref, decoration: const InputDecoration(labelText: 'Reference (optional)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
          ElevatedButton(onPressed: valid ? () => Get.back(result: true) : null, child: const Text('Record')),
        ],
      );
    }));
    if (ok != true) return;
    await _act(() => RiderFinanceService.recordCodCash(
          riderUserId: r.riderUserId,
          amount: double.parse(amount.text.trim()),
          method: method,
          reference: ref.text.trim().isEmpty ? null : ref.text.trim(),
        ));
  }

  Future<void> _openHistory(RiderFinanceRow r) async {
    await Get.bottomSheet(
      _RiderSheet(
        title: r.displayName,
        subtitle: 'Delivery earnings and payout history',
        load: () async {
          final orders = await RiderFinanceService.orders(riderUserId: r.riderUserId);
          final payouts = _payouts.where((p) => p.riderUserId == r.riderUserId).toList();
          return [
            _heading('Payouts'),
            if (payouts.isEmpty) _empty('No payouts yet.'),
            ...payouts.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _payoutCard(p, showRider: false, actions: false),
                )),
            const SizedBox(height: 10),
            _heading('Delivered orders'),
            if (orders.isEmpty) _empty('No delivered orders yet.'),
            ...orders.map((o) => RiderOrderTile(order: o)),
          ];
        },
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  Future<void> _openPayoutOrders(RiderPayout p) async {
    await Get.bottomSheet(
      _RiderSheet(
        title: 'Payout #${p.id}',
        subtitle: '${_riderName(p.riderUserId)} · ${p.status}',
        load: () async {
          final orders = await RiderFinanceService.orders(riderUserId: p.riderUserId, payoutId: p.id);
          if (orders.isEmpty && (p.status == 'failed' || p.status == 'cancelled')) {
            return [_empty('The orders of this payout were released and can be paid again.')];
          }
          return [
            _heading('${orders.length} order(s) · ${fmtRs(p.amount)}'),
            ...orders.map((o) => RiderOrderTile(order: o)),
          ];
        },
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  Widget _heading(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      );

  Widget _empty(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(t, style: const TextStyle(color: AppColors.textHint, fontSize: 12)),
      );
}

class RiderOrderTile extends StatelessWidget {
  final RiderEarningOrder order;
  const RiderOrderTile({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    final (label, color) = switch (o.settlement) {
      'kept_cod' => ('KEPT FROM COD', AppColors.success),
      'paid' => ('PAID', AppColors.success),
      'in_process' => ('IN PROCESS', AppColors.info),
      _ => ('UNPAID', AppColors.warning),
    };
    final d = o.deliveredAt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PortalSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        radius: 14,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Order #${o.orderId} · ${o.isCod ? 'COD' : 'Online'}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Text(
                    '${d == null ? '' : '${d.day}/${d.month}/${d.year} · '}'
                    'Delivery ${fmtRs(o.deliveryCharge)} − ${fmtRs(o.commission)}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(fmtRs(o.earning), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success)),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RiderSheet extends StatelessWidget {
  final String title, subtitle;
  final Future<List<Widget>> Function() load;
  const _RiderSheet({required this.title, required this.subtitle, required this.load});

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
