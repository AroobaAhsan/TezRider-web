import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../controllers/vendor_controller.dart';
import '../../services/user_lookup.dart';
import '../../services/vendor_finance_live.dart';
import '../../services/vendor_finance_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';
import '../../widgets/portal_charts.dart';
import '../../widgets/vendor_finance_widgets.dart';
import '../../utils/value_parsing.dart';

/// Payment & Earnings: the vendor's own sales from vendor_orders.
class VendorEarningsScreen extends StatefulWidget {
  const VendorEarningsScreen({super.key});
  @override
  State<VendorEarningsScreen> createState() => _VendorEarningsScreenState();
}

class _Sale {
  final String id;
  final double amount;
  final String status;
  final DateTime? at;
  _Sale(this.id, this.amount, this.status, this.at);
}

class _VendorEarningsScreenState extends State<VendorEarningsScreen> {
  final _db = Supabase.instance.client;
  bool _loading = true;
  bool _areaMode = true;
  String? _error;
  List<_Sale> _all = [];
  String _period = '7d'; // today | 7d | 30d | all

  // Commission & payouts (null = module not installed on the database yet).
  MyVendorFinance? _fin;
  List<VendorLedgerEntry> _ledger = [];
  List<VendorPayout> _payouts = [];
  String? _finError;
  bool _showAllLedger = false;

  // Live updates: admin payout / commission changes show up without reload.
  VendorFinanceLive? _live;
  String? _vendorUserId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _live?.stop();
    super.dispose();
  }

  void _startLive(String vendorUserId) {
    if (_live != null && _vendorUserId == vendorUserId) return;
    _vendorUserId = vendorUserId;
    _live?.stop();
    _live = VendorFinanceLive(
      vendorUserId: vendorUserId,
      onChange: () async {
        await _loadFinance(vendorUserId);
        if (mounted) setState(() {});
      },
    )..start();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final email = _db.auth.currentUser?.email;
      if (email == null) throw 'You are not signed in.';
      final u = await UserLookup.byEmail(email, columns: 'id');
      if (u == null) throw 'Your account record was not found.';
      List rows;
      try {
        rows = await _db
            .from('vendor_orders')
            .select('id, sub_total, status, created_at, orders!vendor_orders_order_id_fkey(order_status)')
            .eq('vendor_id', u['id'])
            .order('created_at', ascending: false)
            .limit(1000);
      } catch (_) {
        rows = await _db
            .from('vendor_orders')
            .select('id, sub_total, status, created_at')
            .eq('vendor_id', u['id'])
            .order('created_at', ascending: false)
            .limit(1000);
      }
      _all = rows
          .map<_Sale>((r) {
            final map = Map<String, dynamic>.from(r as Map);
            return _Sale(
              '${map['id']}',
              asDouble(map['sub_total']),
              VendorController.resolveEffectiveStatus(map),
              DateTime.tryParse('${map['created_at']}')?.toLocal(),
            );
          })
          .toList();
      await _loadFinance('${u['id']}');
      _startLive('${u['id']}');
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Server-calculated commission, net earnings and payouts. Never breaks the
  /// existing sales view: on any problem it only shows a message.
  Future<void> _loadFinance(String vendorUserId) async {
    _finError = null;
    try {
      _fin = await VendorFinanceService.mySummary();
      if (_fin != null) {
        _ledger = await VendorFinanceService.ledger(vendorUserId: vendorUserId);
        _payouts = await VendorFinanceService.payouts(vendorUserId: vendorUserId);
      }
    } catch (e) {
      _fin = null;
      _finError = e.toString();
    }
  }

  DateTime get _startOfToday {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool _inPeriod(_Sale s) {
    if (_period == 'all') return true;
    final d = s.at;
    if (d == null) return false;
    switch (_period) {
      case 'today':
        return !d.isBefore(_startOfToday);
      case '30d':
        return !d.isBefore(_startOfToday.subtract(const Duration(days: 29)));
      default:
        return !d.isBefore(_startOfToday.subtract(const Duration(days: 6)));
    }
  }

  String _money(double v) {
    final s = v.round().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return 'PKR $b';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Payment & Earnings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Could not load earnings: $_error', textAlign: TextAlign.center),
                  ),
                )
              : _body(),
    );
  }

  (String, String, List<ChartPoint>) _chartForPeriod(List<_Sale> delivered) {
    if (_period == 'today') {
      final pts = <ChartPoint>[];
      const labels = ['12am', '4am', '8am', '12pm', '4pm', '8pm'];
      for (var b = 0; b < 6; b++) {
        final start = _startOfToday.add(Duration(hours: b * 4));
        final end = start.add(const Duration(hours: 4));
        final sum = delivered
            .where((s) => s.at != null && !s.at!.isBefore(start) && s.at!.isBefore(end))
            .fold<double>(0, (a, s) => a + s.amount);
        pts.add(ChartPoint(labels[b], sum, tooltip: '${labels[b]}: ${_money(sum)}'));
      }
      return ("Today's Earnings", 'Time-of-day delivered revenue (PKR)', pts);
    }

    if (_period == '30d') {
      final pts = <ChartPoint>[];
      final baseStart = _startOfToday.subtract(const Duration(days: 29));
      for (var w = 0; w < 6; w++) {
        final start = baseStart.add(Duration(days: w * 5));
        final end = w == 5 ? _startOfToday.add(const Duration(days: 1)) : start.add(const Duration(days: 5));
        final sum = delivered
            .where((s) => s.at != null && !s.at!.isBefore(start) && s.at!.isBefore(end))
            .fold<double>(0, (a, s) => a + s.amount);
        final lbl = '${start.day}/${start.month}';
        pts.add(ChartPoint(lbl, sum, tooltip: '$lbl+: ${_money(sum)}'));
      }
      return ('Last 30 Days Earnings', '5-day delivered revenue (PKR)', pts);
    }

    if (_period == 'all') {
      const mNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final Map<DateTime, double> byMonth = {};
      for (final s in delivered) {
        final d = s.at;
        if (d == null) continue;
        final key = DateTime(d.year, d.month);
        byMonth[key] = (byMonth[key] ?? 0) + s.amount;
      }
      if (byMonth.isEmpty) {
        final now = DateTime.now();
        final pts = List.generate(6, (i) {
          final m = DateTime(now.year, now.month - (5 - i));
          final lbl = '${mNames[m.month - 1]} ${m.year % 100}';
          return ChartPoint(lbl, 0, tooltip: '$lbl: PKR 0');
        });
        return ('All-Time Earnings', 'Monthly delivered revenue (PKR)', pts);
      }
      final keys = byMonth.keys.toList()..sort();
      final pts = keys.map((k) {
        final lbl = '${mNames[k.month - 1]} ${k.year % 100}';
        final v = byMonth[k] ?? 0;
        return ChartPoint(lbl, v, tooltip: '$lbl: ${_money(v)}');
      }).toList();
      if (pts.length == 1) {
        final first = keys.first;
        final prev = DateTime(first.year, first.month - 1);
        final prevLbl = '${mNames[prev.month - 1]} ${prev.year % 100}';
        pts.insert(0, ChartPoint(prevLbl, 0, tooltip: '$prevLbl: PKR 0'));
      }
      return ('All-Time Earnings', 'Monthly delivered revenue (PKR)', pts);
    }

    final days = List.generate(7, (i) => _startOfToday.subtract(Duration(days: 6 - i)));
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final pts = <ChartPoint>[];
    for (final d in days) {
      final sum = delivered
          .where((s) => s.at != null && s.at!.year == d.year && s.at!.month == d.month && s.at!.day == d.day)
          .fold<double>(0, (a, s) => a + s.amount);
      final lbl = names[d.weekday - 1];
      pts.add(ChartPoint(lbl, sum, tooltip: '$lbl: ${_money(sum)}'));
    }
    return ('Last 7 Days Earnings', 'Daily delivered revenue (PKR)', pts);
  }

  Widget _body() {
    final delivered = _all.where((s) => s.status == 'delivered').toList();
    final inP = delivered.where(_inPeriod).toList();
    final periodTotal = inP.fold<double>(0, (a, s) => a + s.amount);
    final lifetime = delivered.fold<double>(0, (a, s) => a + s.amount);
    final pending = _all
        .where((s) => s.status != 'delivered' && !VendorController.isFailedStatus(s.status))
        .fold<double>(0, (a, s) => a + s.amount);
    final cancelled = _all.where((s) => VendorController.isFailedStatus(s.status)).length;
    final avg = inP.isEmpty ? 0.0 : periodTotal / inP.length;

    final (chartTitle, chartSub, chartPts) = _chartForPeriod(delivered);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1020),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in const [
                  ['today', 'Today'],
                  ['7d', '7 days'],
                  ['30d', '30 days'],
                  ['all', 'All time'],
                ])
                  ChoiceChip(
                    label: Text(
                      p[1],
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _period == p[0] ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                    selected: _period == p[0],
                    selectedColor: AppColors.primaryDark,
                    onSelected: (_) => setState(() => _period = p[0]),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF144819), Color(0xFF1B5E20), Color(0xFF2E7D32)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: AppShadow.card,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Sales (delivered orders)',
                          style: TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _money(periodTotal),
                          style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${inP.length} order(s) · average ${_money(avg)}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 28),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _tile('All-time sales', _money(lifetime), Icons.account_balance_wallet_rounded, AppColors.success),
                const SizedBox(width: 10),
                _tile('In progress', _money(pending), Icons.timelapse_rounded, AppColors.warning),
                const SizedBox(width: 10),
                _tile('Cancelled', '$cancelled', Icons.cancel_rounded, AppColors.error),
              ],
            ),
            const SizedBox(height: 18),
            ..._financeSection(),
            PortalSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: PortalSectionHeader(
                          title: chartTitle,
                          subtitle: chartSub,
                          icon: Icons.bar_chart_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      ChoiceChip(
                        label: Text(
                          _areaMode ? 'Curve' : 'Bars',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        selected: false,
                        onSelected: (_) => setState(() => _areaMode = !_areaMode),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_areaMode)
                    SmoothAreaChart(points: chartPts, color: AppColors.primary, height: 190)
                  else
                    RoundedBarChart(points: chartPts, color: AppColors.primary, height: 175),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const PortalSectionHeader(
              title: 'Recent Delivered Orders',
              subtitle: 'Latest completed sales',
              icon: Icons.receipt_long_rounded,
              color: AppColors.success,
            ),
            const SizedBox(height: 10),
            if (delivered.isEmpty)
              const PortalSurfaceCard(
                child: Center(
                  child: Text('No Data Available — No delivered orders yet.',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
              )
            else
              ...delivered.take(25).map((s) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PortalSurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      radius: 16,
                      child: Row(
                        children: [
                          const EngagingIconBadge(
                            icon: Icons.receipt_long_rounded,
                            color: AppColors.primary,
                            size: 38,
                            iconSize: 18,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Order #${s.id}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                                Text(
                                  s.at == null ? '' : '${s.at!.day}/${s.at!.month}/${s.at!.year}',
                                  style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _money(s.amount),
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success),
                          ),
                        ],
                      ),
                    ),
                  )),
            const SizedBox(height: 14),
            Text(
              _fin == null
                  ? 'Note: these figures are your item sales for delivered orders. Delivery fees, platform charges and bank payouts are not tracked in this portal yet.'
                  : 'Sales figures above are item sales (before commission). Net earnings = sales minus platform commission. '
                      'Delivery fees belong to riders and are not part of your earnings. A payout shows "Paid" only after '
                      'TezRider confirms the transfer with a transaction reference.',
              style: const TextStyle(fontSize: 11, color: AppColors.textHint),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _financeSection() {
    if (_fin == null) {
      if (_finError == null) return const [];
      return [
        PortalSurfaceCard(
          padding: const EdgeInsets.all(14),
          radius: 16,
          child: Text('Commission & payout details are unavailable: $_finError',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ),
        const SizedBox(height: 18),
      ];
    }
    final f = _fin!;
    final t = f.totals;
    final example = computeVendorCommission(1000, f.commissionRate);
    final ledger = _showAllLedger ? _ledger : _ledger.take(15).toList();

    Widget card(String label, String value, IconData icon, Color color, {String? sub}) => PortalSurfaceCard(
          padding: const EdgeInsets.all(14),
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EngagingIconBadge(icon: icon, color: color, size: 34, iconSize: 16),
              const SizedBox(height: 8),
              Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              if (sub != null)
                Text(sub, style: const TextStyle(fontSize: 10, color: AppColors.textHint), maxLines: 2),
            ],
          ),
        );

    final cards = [
      card('Total sales (delivered)', fmtRs(t.gross), Icons.storefront_rounded, AppColors.primary,
          sub: '${t.orders} order(s)'),
      card('Platform commission', fmtRs(t.commission), Icons.account_balance_rounded, AppColors.pastelLavenderInk),
      card('Net earnings', fmtRs(t.net), Icons.payments_rounded, AppColors.success),
      card('Pending payout', fmtRs(t.unpaid), Icons.pending_actions_rounded, AppColors.warning,
          sub: 'Earned, not yet paid'),
      card('Payout in process', fmtRs(t.inProcess), Icons.timelapse_rounded, AppColors.info),
      card('Paid to you', fmtRs(t.paid), Icons.verified_rounded, AppColors.success, sub: 'Confirmed transfers'),
    ];

    return [
      PortalSurfaceCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PortalSectionHeader(
              title: 'Earnings & Payouts',
              subtitle: 'Calculated by TezRider for delivered orders',
              icon: Icons.account_balance_wallet_rounded,
              color: AppColors.primary,
              trailing: StatusPillBadge(
                label: '${fmtPct(f.commissionRate)} COMMISSION',
                color: AppColors.pastelLavenderInk,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primarySurface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'How it works: for every delivered order, TezRider keeps ${fmtPct(f.commissionRate)} of your item sales '
                '(${f.hasOverride ? 'your agreed rate' : 'platform rate'}). Example: ${fmtRs(example.gross)} sale → '
                '${fmtRs(example.commission)} commission → you receive ${fmtRs(example.net)}. '
                'Cancelled, refunded and failed-payment orders earn nothing.',
                style: const TextStyle(fontSize: 12, color: AppColors.primaryDark, height: 1.35),
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, c) {
              const gap = 10.0;
              final cols = c.maxWidth >= 760 ? 3 : 2;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: cards.map((e) => SizedBox(width: w, child: e)).toList(),
              );
            }),
            if (f.inProgressOrders > 0) ...[
              const SizedBox(height: 12),
              Text(
                '${f.inProgressOrders} order(s) still in progress worth ${fmtRs(f.inProgressGross)} in sales. '
                'If delivered at your current rate you would receive about ${fmtRs(f.inProgressEstNet)}.',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
            if (t.reversedOrders > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${t.reversedOrders} order(s) were cancelled or refunded after delivery and are excluded.',
                    style: const TextStyle(fontSize: 12, color: AppColors.error)),
              ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      const PortalSectionHeader(
        title: 'Per-order earnings',
        subtitle: 'Sale, commission and what you receive for each delivered order',
        icon: Icons.receipt_long_rounded,
        color: AppColors.success,
      ),
      const SizedBox(height: 10),
      if (_ledger.isEmpty)
        const PortalSurfaceCard(
          child: Center(
            child: Text('No earning records yet. They appear here when an order is delivered.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
          ),
        )
      else ...[
        ...ledger.map((e) => LedgerEntryTile(entry: e)),
        if (_ledger.length > 15)
          Center(
            child: TextButton(
              onPressed: () => setState(() => _showAllLedger = !_showAllLedger),
              child: Text(_showAllLedger ? 'Show less' : 'Show all ${_ledger.length}'),
            ),
          ),
      ],
      const SizedBox(height: 18),
      const PortalSectionHeader(
        title: 'Payout history',
        subtitle: 'Payments TezRider has scheduled or sent to you',
        icon: Icons.outbox_rounded,
        color: AppColors.info,
      ),
      const SizedBox(height: 10),
      if (_payouts.isEmpty)
        const PortalSurfaceCard(
          child: Center(child: Text('No payouts yet.', style: TextStyle(color: AppColors.textSecondary))),
        )
      else
        ..._payouts.map((p) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PortalSurfaceCard(
                padding: const EdgeInsets.all(14),
                radius: 16,
                child: Row(
                  children: [
                    const EngagingIconBadge(icon: Icons.outbox_rounded, color: AppColors.info, size: 36, iconSize: 17),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Payout #${p.id}${p.method.isNotEmpty ? ' · ${p.method}' : ''}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text(
                            [
                              financeDate(p.completedAt ?? p.createdAt),
                              if (!p.isManual) '${p.entryCount} order(s)',
                              if ((p.reference ?? '').isNotEmpty && p.status == 'completed') 'Ref ${p.reference}',
                              if ((p.failureReason ?? '').isNotEmpty) p.failureReason!,
                              if ((p.note ?? '').isNotEmpty) p.note!,
                            ].join(' · '),
                            style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(fmtRs(p.amount), style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        StatusPillBadge(
                          label: p.status == 'completed' ? 'PAID' : p.status.toUpperCase(),
                          color: payoutStatusColor(p.status),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )),
      const SizedBox(height: 18),
    ];
  }

  Widget _tile(String label, String value, IconData icon, Color color) => Expanded(
        child: PortalSurfaceCard(
          padding: const EdgeInsets.all(14),
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EngagingIconBadge(icon: icon, color: color, size: 36, iconSize: 17),
              const SizedBox(height: 10),
              Text(
                value,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
        ),
      );
}
