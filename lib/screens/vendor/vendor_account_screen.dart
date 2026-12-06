import 'package:flutter/material.dart';

import '../../services/user_lookup.dart';

import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_theme.dart';
import 'widgets/settings_form.dart';
import '../../controllers/auth_controller.dart';

/// Account Settings: contact details and password for the signed-in vendor.
class VendorAccountScreen extends StatefulWidget {
  const VendorAccountScreen({super.key});
  @override
  State<VendorAccountScreen> createState() => _VendorAccountScreenState();
}

class _VendorAccountScreenState extends State<VendorAccountScreen> {
  final _db = Supabase.instance.client;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _cur = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  bool _loading = true, _savingProfile = false, _savingPw = false;
  bool _hideCur = true, _hideNew = true;
  String? _profileMsg, _pwMsg;
  bool _profileOk = false, _pwOk = false;
  dynamic _id;
  String _email = '', _status = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _cur, _new, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final email = _db.auth.currentUser?.email;
      if (email == null) throw 'You are not signed in.';
      _email = email;
      final r = await UserLookup.byEmail(email, columns: 'id, name, phone, verification_status');
      if (r == null) throw 'Your account record was not found.';
      _id = r['id'];
      _name.text = (r['name'] ?? '').toString();
      _phone.text = (r['phone'] ?? '').toString();
      _status = (r['verification_status'] ?? '').toString();
    } catch (e) {
      _profileMsg = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveProfile() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    setState(() {
      _profileMsg = null;
      _profileOk = false;
    });
    if (name.length < 2) return setState(() => _profileMsg = 'Enter your name.');
    if (phone.isNotEmpty && !RegExp(r'^\+?[0-9 \-]{10,16}$').hasMatch(phone)) {
      return setState(() => _profileMsg = 'Enter a valid phone number (10-15 digits).');
    }
    setState(() => _savingProfile = true);
    try {
      final rows = await _db
          .from('users')
          .update({'name': name, 'phone': phone.isEmpty ? null : phone})
          .eq('id', _id)
          .select('id');
      if (rows.isEmpty) throw 'The database did not allow this change.';
      _profileOk = true;
      _profileMsg = 'Saved.';
    } catch (e) {
      _profileMsg = 'Could not save: ${e is PostgrestException ? e.message : e}';
    }
    if (mounted) setState(() => _savingProfile = false);
  }

  Future<void> _changePassword() async {
    setState(() {
      _pwMsg = null;
      _pwOk = false;
    });
    final cur = _cur.text, nw = _new.text;
    if (cur.isEmpty) return setState(() => _pwMsg = 'Enter your current password.');
    if (nw.length < 8) return setState(() => _pwMsg = 'New password must be at least 8 characters.');
    if (nw == cur) return setState(() => _pwMsg = 'New password must be different from the current one.');
    if (nw != _confirm.text) return setState(() => _pwMsg = 'The two new passwords do not match.');

    setState(() => _savingPw = true);
    try {
      // prove the current password first
      await _db.auth.signInWithPassword(email: _email, password: cur);
    } on AuthException {
      if (mounted) {
        setState(() {
          _savingPw = false;
          _pwMsg = 'Current password is incorrect.';
        });
      }
      return;
    } catch (e) {
      if (mounted) {
        setState(() {
          _savingPw = false;
          _pwMsg = 'Could not verify your password: $e';
        });
      }
      return;
    }
    try {
      await _db.auth.updateUser(UserAttributes(password: nw));
      _pwOk = true;
      _pwMsg = 'Password changed.';
      _cur.clear();
      _new.clear();
      _confirm.clear();
    } on AuthException catch (e) {
      _pwMsg = e.message;
    } catch (e) {
      _pwMsg = 'Could not change password: $e';
    }
    if (mounted) setState(() => _savingPw = false);
  }

  Future<void> _signOut() => Get.find<AuthController>().logout();

  InputDecoration _dec(String label, IconData icon, {Widget? suffix}) =>
      settingsInputDecoration(label, icon, suffix: suffix);

  Widget _msg(String? m, bool ok) => m == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            m,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ok ? AppColors.success : AppColors.error,
            ),
          ),
        );

  Widget _card(String title, List<Widget> children) => SettingsSectionCard(title: title, children: children);

  @override
  Widget build(BuildContext context) {
    return VendorSettingsScaffold(
      title: 'Account Settings',
      loading: _loading,
      children: [
        _card('Contact details', [
          TextField(controller: _name, decoration: _dec('Your name', Icons.person_outline_rounded)),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: _dec('Phone number', Icons.phone_outlined),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: _email,
            enabled: false,
            decoration: _dec('Email (sign-in)', Icons.mail_outline_rounded),
          ),
          if (_status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Account status: $_status',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ),
          _msg(_profileMsg, _profileOk),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: _savingProfile ? null : _saveProfile,
              child: BusyButtonLabel(busy: _savingProfile, label: 'Save details'),
            ),
          ),
        ]),
        _card('Change password', [
          TextField(
            controller: _cur,
            obscureText: _hideCur,
            decoration: _dec(
              'Current password',
              Icons.lock_outline_rounded,
              suffix: IconButton(
                icon: Icon(_hideCur ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                onPressed: () => setState(() => _hideCur = !_hideCur),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _new,
            obscureText: _hideNew,
            decoration: _dec(
              'New password (min 8 characters)',
              Icons.lock_reset_rounded,
              suffix: IconButton(
                icon: Icon(_hideNew ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                onPressed: () => setState(() => _hideNew = !_hideNew),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirm,
            obscureText: _hideNew,
            decoration: _dec('Repeat new password', Icons.lock_reset_rounded),
          ),
          _msg(_pwMsg, _pwOk),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: _savingPw ? null : _changePassword,
              child: BusyButtonLabel(busy: _savingPw, label: 'Change password'),
            ),
          ),
        ]),
        SizedBox(
          height: 46,
          child: OutlinedButton.icon(
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded, color: AppColors.error, size: 18),
            label: const Text(
              'Sign out',
              style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
