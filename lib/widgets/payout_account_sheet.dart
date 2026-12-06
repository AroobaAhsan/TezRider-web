import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';

class RiderPayoutSheet extends StatefulWidget {
  final dynamic riderUserId;

  final bool forVendor;
  const RiderPayoutSheet({super.key, required this.riderUserId, this.forVendor = false});

  static Future<void> show(dynamic riderUserId, {bool forVendor = false}) => Get.bottomSheet(
        RiderPayoutSheet(riderUserId: riderUserId, forVendor: forVendor),
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
      );

  static String? validate({required String method, required String title, required String number}) {
    if (!['jazzcash', 'easypaisa', 'bank'].contains(method)) return 'Choose a payout method.';
    if (title.trim().length < 3) return 'Enter the account title (as on the account).';
    final n = number.replaceAll(' ', '');
    if (method == 'bank') {
      if (!RegExp(r'^[A-Za-z0-9]{10,34}$').hasMatch(n)) return 'Enter a valid IBAN / account number.';
    } else if (!RegExp(r'^(\+92|0)3\d{9}$').hasMatch(n)) {
      return 'Enter the wallet mobile number (e.g. 03001234567).';
    }
    return null;
  }

  @override
  State<RiderPayoutSheet> createState() => _RiderPayoutSheetState();
}

class _RiderPayoutSheetState extends State<RiderPayoutSheet> {
  final _db = Supabase.instance.client;
  final _title = TextEditingController();
  final _number = TextEditingController();
  final _bank = TextEditingController();
  String _method = 'jazzcash';
  bool _loading = true;
  bool _saving = false;
  bool _notSetUp = false;
  List<Map<String, dynamic>> _settlements = [];
  String _verification = 'missing';
  String? _rejection;

  String get _table => widget.forVendor ? 'vendor_payout_accounts' : 'rider_payout_accounts';
  String get _key => widget.forVendor ? 'vendor_user_id' : 'rider_user_id';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _number.dispose();
    _bank.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final acc = await _db.from(_table).select().eq(_key, widget.riderUserId).maybeSingle();
      if (acc != null) {
        _verification = (acc['verification_status'] ?? 'pending').toString();
        _rejection = acc['rejection_reason']?.toString();
        _method = (acc['method'] ?? 'jazzcash').toString();
        _title.text = (acc['account_title'] ?? '').toString();
        _number.text = (acc['account_number'] ?? '').toString();
        _bank.text = (acc['bank_name'] ?? '').toString();
      }
      final rows = await _db
          .from(widget.forVendor ? 'vendor_payouts' : 'rider_cod_settlements')
          .select('*')
          .eq(_key, widget.riderUserId)
          .order('created_at', ascending: false)
          .limit(20) as List;
      _settlements = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on PostgrestException catch (e) {
      _notSetUp = e.code == '42P01' || e.code == 'PGRST205' || e.message.contains('payout_accounts');
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final err = RiderPayoutSheet.validate(method: _method, title: _title.text, number: _number.text);
    if (err != null) {
      Get.snackbar('Check payout details'.tr, err, backgroundColor: AppColors.error, colorText: Colors.white);
      return;
    }
    setState(() => _saving = true);
    try {
      await _db.from(_table).upsert({
        _key: widget.riderUserId,
        'method': _method,
        'account_title': _title.text.trim(),
        'account_number': _number.text.replaceAll(' ', ''),
        'bank_name': _method == 'bank' ? _bank.text.trim() : null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: _key);
      Get.back();
      Get.snackbar('Payout account saved'.tr, 'Tez Rider will verify it. Only you and Tez Rider admins can see it.'.tr,
          backgroundColor: AppColors.success, colorText: Colors.white);
    } catch (e) {
      Get.snackbar('Could not save'.tr, 'Please try again. ($e)', backgroundColor: AppColors.error, colorText: Colors.white);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: _loading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
          : SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(
                  child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 14),
                Text('Payout Account & Settlement'.tr,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text(
                  widget.forVendor
                      ? 'Tez Rider collects cash on delivery and pays your product amount to this account. '
                          'It must be verified by Tez Rider before payouts. Only you and admins can see it — never customers.'
                      : 'Customers pay you in cash. You keep your earning and hand the rest to Tez Rider. '
                          'This account must be verified before you can take orders. Only you and admins can see it — never customers.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 10),
                _verificationChip(),
                const SizedBox(height: 18),
                if (_notSetUp)
                  Text('Payout accounts are not set up yet. Ask the admin to run the payout / verification migrations.'.tr,
                      style: TextStyle(color: AppColors.error, fontSize: 12.5))
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _method,
                    decoration: _dec('Payout method', Icons.account_balance_wallet_outlined),
                    items: [
                      DropdownMenuItem(value: 'jazzcash', child: Text('JazzCash'.tr)),
                      DropdownMenuItem(value: 'easypaisa', child: Text('EasyPaisa'.tr)),
                      DropdownMenuItem(value: 'bank', child: Text('Bank account (IBAN)'.tr)),
                    ],
                    onChanged: (v) => setState(() => _method = v ?? 'jazzcash'),
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: _title, decoration: _dec('Account title', Icons.badge_outlined)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _number,
                    keyboardType: _method == 'bank' ? TextInputType.text : TextInputType.phone,
                    decoration: _dec(_method == 'bank' ? 'IBAN / account number' : 'Wallet mobile number', Icons.numbers_rounded),
                  ),
                  if (_method == 'bank') ...[
                    const SizedBox(height: 12),
                    TextField(controller: _bank, decoration: _dec('Bank name', Icons.account_balance_outlined)),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _saving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : Text('Save payout account'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Text(widget.forVendor ? 'Payouts from Tez Rider' : 'Cash handed over (recorded by admin)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                const SizedBox(height: 8),
                if (_settlements.isEmpty)
                  Text('No settlements recorded yet.'.tr, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary))
                else
                  for (final s in _settlements)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                          const {'failed', 'disputed', 'pending'}.contains(s['status'])
                              ? Icons.error_outline_rounded
                              : Icons.check_circle_rounded,
                          color: const {'failed', 'disputed'}.contains(s['status'])
                              ? AppColors.error
                              : (s['status'] == 'pending' ? AppColors.warning : AppColors.success)),
                      trailing: s['status'] == null
                          ? null
                          : Text(s['status'].toString(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      title: Text('PKR ${((s['amount'] as num?) ?? 0).toStringAsFixed(0)} · ${(s['method'] ?? 'cash').toString().toUpperCase()}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([
                        if ((s['reference'] ?? '').toString().isNotEmpty) 'Ref ${s['reference']}',
                        DateFormat('d MMM yyyy, h:mm a').format(DateTime.tryParse(s['created_at'].toString())?.toLocal() ?? DateTime.now()),
                      ].join(' · ')),
                    ),
              ]),
            ),
    );
  }

  Widget _verificationChip() {
    final (text, color) = switch (_verification) {
      'verified' => ('Verified by Tez Rider', AppColors.success),
      'rejected' => ('Rejected${(_rejection ?? '').isNotEmpty ? ': $_rejection' : ''} — please correct it', AppColors.error),
      'pending' => ('Waiting for Tez Rider verification', AppColors.warning),
      _ => ('Not added yet', AppColors.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(_verification == 'verified' ? Icons.verified_rounded : Icons.info_outline_rounded, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5))),
      ]),
    );
  }
}
