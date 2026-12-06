import 'package:flutter/material.dart';
import '../../services/user_lookup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_theme.dart';

/// Reviews & Ratings: reviews customers left for this vendor
/// (public.reviews where reviewee_id = vendor user id).
class VendorReviewsScreen extends StatefulWidget {
  const VendorReviewsScreen({super.key});
  @override
  State<VendorReviewsScreen> createState() => _VendorReviewsScreenState();
}

class _VendorReviewsScreenState extends State<VendorReviewsScreen> {
  final _db = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _reviews = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final authUser = _db.auth.currentUser;
      final email = authUser?.email;
      if (authUser == null || email == null) throw 'You are not signed in.';
      final u = await UserLookup.byEmail(email, columns: 'id');

      final Map<String, Map<String, dynamic>> merged = {};
      final isUuid = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(authUser.id);

      if (isUuid) {
        try {
          final rows = await _db
              .from('reviews')
              .select('id, order_id, rating, comment, created_at')
              .eq('reviewee_id', authUser.id)
              .order('created_at', ascending: false)
              .limit(300) as List;
          for (final raw in rows) {
            final m = Map<String, dynamic>.from(raw as Map);
            merged['${m['id'] ?? merged.length}'] = m;
          }
        } catch (_) {}
      }

      if (u != null && u['id'] != null) {
        try {
          final voRows = await _db
              .from('vendor_orders')
              .select('order_id')
              .eq('vendor_id', u['id'])
              .limit(300) as List;
          final orderIds = voRows
              .map((v) => v['order_id'])
              .where((id) => id != null)
              .toSet()
              .toList();
          if (orderIds.isNotEmpty) {
            final rows = await _db
                .from('reviews')
                .select('id, order_id, reviewee_id, rating, comment, created_at')
                .inFilter('order_id', orderIds)
                .order('created_at', ascending: false)
                .limit(300) as List;
            for (final raw in rows) {
              final m = Map<String, dynamic>.from(raw as Map);
              final rid = m['reviewee_id']?.toString();
              if (rid == null || rid.isEmpty || rid == authUser.id || rid == u['id'].toString()) {
                merged['${m['id'] ?? merged.length}'] = m;
              }
            }
          }
        } catch (_) {}
      }

      final list = merged.values.toList()
        ..sort((a, b) => '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'));
      _reviews = list;
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  int _stars(dynamic v) => v is num ? v.round().clamp(0, 5) : 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Reviews & Ratings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
        actions: [IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load reviews: $_error', textAlign: TextAlign.center)))
              : _reviews.isEmpty
                  ? const Center(
                      child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('No Data Available — No reviews yet.\nCustomers can rate you after their order is delivered.',
                              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary))))
                  : _list(),
    );
  }

  Widget _list() {
    final count = _reviews.length;
    final avg = _reviews.fold<double>(0, (a, r) => a + _stars(r['rating'])) / count;
    final dist = List<int>.filled(6, 0);
    for (final r in _reviews) {
      dist[_stars(r['rating'])]++;
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Column(children: [
            Text(avg.toStringAsFixed(1), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900)),
            _starRow(avg.round()),
            const SizedBox(height: 4),
            Text('$count review(s)', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ]),
          const SizedBox(width: 20),
          Expanded(
            child: Column(children: [
              for (var s = 5; s >= 1; s--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Text('$s', style: const TextStyle(fontSize: 11)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: count == 0 ? 0 : dist[s] / count,
                          minHeight: 7,
                          backgroundColor: AppColors.bgSection,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(width: 22, child: Text('${dist[s]}', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary))),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      ..._reviews.map((r) {
        final d = DateTime.tryParse('${r['created_at']}')?.toLocal();
        final comment = (r['comment'] ?? '').toString().trim();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _starRow(_stars(r['rating'])),
              const Spacer(),
              Text(d == null ? '' : '${d.day}/${d.month}/${d.year}',
                  style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
            ]),
            const SizedBox(height: 6),
            Text(comment.isEmpty ? 'No comment' : comment,
                style: TextStyle(fontSize: 13, color: comment.isEmpty ? AppColors.textHint : AppColors.textPrimary)),
            const SizedBox(height: 4),
            Text('Order #${r['order_id']}', style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
          ]),
        );
      }),
    ]);
  }

  Widget _starRow(int n) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
            5, (i) => Icon(i < n ? Icons.star_rounded : Icons.star_outline_rounded, size: 18, color: AppColors.warning)),
      );
}