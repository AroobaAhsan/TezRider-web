import 'package:flutter/material.dart';
import '../services/user_lookup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../utils/store_time.dart';

/// Open / closed switch and opening hours for the vendor's store.
/// Columns used: users.is_store_open, opening_time, closing_time (phase 3).
class VendorStoreStatusCard extends StatefulWidget {
  const VendorStoreStatusCard({super.key});
  @override
  State<VendorStoreStatusCard> createState() => _VendorStoreStatusCardState();
}

class _VendorStoreStatusCardState extends State<VendorStoreStatusCard> {
  final _db = Supabase.instance.client;
  bool _loading = true, _saving = false, _open = true;
  String _openT = '09:00', _closeT = '23:00';
  dynamic _id;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final email = _db.auth.currentUser?.email;
      if (email == null) throw 'You are not signed in.';
      final r = await UserLookup.byEmail(email, columns: 'id, is_store_open, opening_time, closing_time');
      if (r == null) throw 'Your account record was not found.';
      _id = r['id'];
      _open = r['is_store_open'] != false;
      _openT = (r['opening_time'] ?? '09:00').toString();
      _closeT = (r['closing_time'] ?? '23:00').toString();
    } catch (e) {
      _error = 'Store hours are not available yet ($e).';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save(Map<String, dynamic> patch) async {
    setState(() => _saving = true);
    try {
      final rows = await _db.from('users').update(patch).eq('id', _id).select('id');
      if (rows.isEmpty) throw 'The database did not allow this change.';
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
      await _load();
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _pick(bool opening) async {
    final picked = await showTimePicker(
        context: context, initialTime: parseStoreTime(opening ? _openT : _closeT));
    if (picked == null) return;
    final v = formatStoreTime(picked);
    setState(() => opening ? _openT = v : _closeT = v);
    await _save(opening ? {'opening_time': v} : {'closing_time': v});
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
          padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }
    if (_error != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: (_open ? AppColors.success : AppColors.error).withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(_open ? Icons.storefront_rounded : Icons.store_mall_directory_outlined,
              color: _open ? AppColors.success : AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_open ? 'Store is OPEN' : 'Store is CLOSED',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text(_open ? 'Customers can order from you.' : 'New orders are paused.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          Switch(
            value: _open,
            onChanged: _saving
                ? null
                : (v) {
                    setState(() => _open = v);
                    _save({'is_store_open': v});
                  },
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _saving ? null : () => _pick(true),
              icon: const Icon(Icons.wb_sunny_outlined, size: 16),
              label: Text('Opens $_openT'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _saving ? null : () => _pick(false),
              icon: const Icon(Icons.nightlight_outlined, size: 16),
              label: Text('Closes $_closeT'),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        const Text(
          'Customers can order only between these times. Set the same opening and closing time to stay open 24 hours.',
          style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
        ),
      ]),
    );
  }
}