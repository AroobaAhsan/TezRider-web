import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/account_guard.dart';
import '../services/user_lookup.dart';
import '../theme/app_theme.dart';
import 'vendor_signup_validator.dart';

// Kept for existing imports of VendorSignupValidator from this file.
export 'vendor_signup_validator.dart';

/// Sign-in / Vendor-registration page of the web portal matching the TezRider
/// visual language: role selector dropdown for Admin (blue, sign-in only) &
/// Vendor (green-orange, Sign In + Create Account tabs).
class WebLoginScreen extends StatefulWidget {
  final String? initialRole;
  const WebLoginScreen({super.key, this.initialRole});
  @override
  State<WebLoginScreen> createState() => _WebLoginScreenState();
}

enum _PortalRole { admin, vendor }

class _WebLoginScreenState extends State<WebLoginScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _cnic = TextEditingController();
  final _storeName = TextEditingController();
  final _pass = TextEditingController();
  final _db = Supabase.instance.client;
  bool _loading = false;
  bool _obscure = true;
  bool _isCreateAccount = false;
  String? _error;
  String? _successMsg;
  _PortalRole _selectedRole = _PortalRole.vendor;

  @override
  void initState() {
    super.initState();
    final argRole = (widget.initialRole ?? Get.arguments?.toString() ?? '')
        .trim()
        .toLowerCase();
    if (argRole == 'admin') {
      _selectedRole = _PortalRole.admin;
    } else if (argRole == 'vendor') {
      _selectedRole = _PortalRole.vendor;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _cnic.dispose();
    _storeName.dispose();
    _pass.dispose();
    super.dispose();
  }

  bool get _showingVendorSignup =>
      _selectedRole == _PortalRole.vendor && _isCreateAccount;

  Future<void> _restoreSession() async {
    final u = _db.auth.currentUser;
    if (u?.email == null) return;
    setState(() => _loading = true);
    await _enter(u!.email!);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    final pass = _pass.text;
    if (email.isEmpty || pass.isEmpty) {
      setState(() {
        _error = 'Enter your email and password.';
        _successMsg = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _successMsg = null;
    });
    try {
      final res = await _db.auth.signInWithPassword(email: email, password: pass);
      if (res.session == null) {
        setState(() => _error = 'Sign in failed. Check your credentials.');
      } else {
        await _enter(email);
      }
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Something went wrong. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createVendorAccount() async {
    if (_selectedRole != _PortalRole.vendor) return;
    final name = _name.text.trim();
    final email = _email.text.trim();
    final phone = _phone.text.trim();
    final cnicRaw = _cnic.text.trim();
    final storeName = _storeName.text.trim();
    final pass = _pass.text;

    if (name.isEmpty || email.isEmpty || pass.isEmpty) {
      setState(() {
        _error = 'Please fill all required fields';
        _successMsg = null;
      });
      return;
    }
    if (!VendorSignupValidator.isValidEmail(email)) {
      setState(() {
        _error = 'Enter a valid email address';
        _successMsg = null;
      });
      return;
    }
    if (pass.length < 6) {
      setState(() {
        _error = 'Password must be at least 6 characters';
        _successMsg = null;
      });
      return;
    }
    if (cnicRaw.isEmpty) {
      setState(() {
        _error = 'CNIC is required for vendors';
        _successMsg = null;
      });
      return;
    }
    if (!VendorSignupValidator.isValidCnic(cnicRaw)) {
      setState(() {
        _error = 'CNIC must be 13 digits, e.g. 37405-1234567-9';
        _successMsg = null;
      });
      return;
    }
    if (storeName.isEmpty) {
      setState(() {
        _error = 'Shop/store name is required for vendors';
        _successMsg = null;
      });
      return;
    }

    final formattedCnic = VendorSignupValidator.formatCnic(cnicRaw);

    setState(() {
      _loading = true;
      _error = null;
      _successMsg = null;
    });

    try {
      final res = await _db.auth.signUp(
        email: email,
        password: pass,
        data: {
          'name': name,
          'role': 'vendor',
          'phone': phone,
          'cnic': formattedCnic,
          'store_name': storeName,
        },
      );

      if (res.user == null) {
        setState(() => _error = 'Sign up failed. Please try again.');
        return;
      }
      if (res.user!.identities != null && res.user!.identities!.isEmpty) {
        setState(() => _error = 'This email is already registered. Try signing in instead.');
        return;
      }

      try {
        await _db.from('users').upsert({
          'name': name,
          'email': email,
          'phone': phone,
          'role': 'vendor',
          'verification_status': 'pending',
          'cnic': formattedCnic,
        }, onConflict: 'email');
      } catch (_) {}

      try {
        final userRecord = await UserLookup.byEmail(email);
        if (userRecord != null) {
          await _db.from('vendors').upsert({
            'user_id': userRecord['id'],
            'store_name': storeName,
            'is_active': true,
          }, onConflict: 'user_id');
        }
      } catch (_) {}

      final needsConfirmation = res.session == null;
      if (!needsConfirmation) {
        // Unapproved vendor accounts must wait for admin approval before portal access.
        await AccountGuard.signOutRestricted();
      }

      _pass.clear();
      _name.clear();
      _phone.clear();
      _cnic.clear();
      _storeName.clear();

      if (mounted) {
        setState(() {
          _isCreateAccount = false;
          _error = null;
          _successMsg = needsConfirmation
              ? 'Vendor account created! Please verify your email and wait for admin approval before signing in.'
              : 'Vendor account created and submitted for admin approval. You can sign in once approved.';
        });
      }
    } on AuthApiException catch (e) {
      _setSignupError(e.statusCode?.toString() ?? '', e.message);
    } on AuthException catch (e) {
      _setSignupError('', e.message);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('already registered') ||
          msg.contains('already exists') ||
          msg.contains('duplicate')) {
        setState(() => _error = 'This email is already registered. Try signing in instead.');
      } else if (msg.contains('network') ||
          msg.contains('socket') ||
          msg.contains('connection')) {
        setState(() => _error = 'No internet connection. Please check your network.');
      } else {
        setState(() => _error = 'Sign up failed: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _setSignupError(String code, String message) {
    final msg = message.toLowerCase();
    String formatted;
    if (code == '422' ||
        msg.contains('already registered') ||
        msg.contains('already been registered') ||
        msg.contains('already exists') ||
        msg.contains('user_already_exists')) {
      formatted = 'This email is already registered. Try signing in instead.';
    } else if (msg.contains('rate limit') || msg.contains('too many') || code == '429') {
      formatted = 'Too many attempts. Please wait a moment and try again.';
    } else if (msg.contains('weak password') || msg.contains('password should be')) {
      formatted = 'Password is too weak. Use at least 6 characters with letters and numbers.';
    } else if (msg.contains('invalid email') || msg.contains('unable to validate email')) {
      formatted = 'Invalid email address. Please check and try again.';
    } else if (msg.contains('signup') && msg.contains('disabled')) {
      formatted = 'New registrations are currently disabled. Please contact support.';
    } else {
      formatted = 'Sign up failed: $message';
    }
    if (mounted) setState(() => _error = formatted);
  }

  Future<void> _deny(String msg) async {
    await AccountGuard.signOutRestricted();
    if (mounted) setState(() => _error = msg);
  }

  /// Decides where the signed-in account may go.
  Future<void> _enter(String email) async {
    try {
      final rec = await UserLookup.byEmail(email, columns: '*');
      if (rec == null) {
        await _deny('No profile found for this account.');
        return;
      }
      if (AccountGuard.isRestricted(rec)) {
        await _deny(AccountGuard.message(rec));
        return;
      }

      final role = (rec['role'] ?? '').toString();
      if (role == 'vendor') {
        final st = (rec['verification_status'] ?? 'pending').toString();
        if (st != 'approved') {
          await _deny(
            st == 'rejected'
                ? 'Your vendor application was rejected.'
                : 'Your vendor account is still waiting for admin approval.',
          );
          return;
        }
      } else if (role != 'admin') {
        await _deny(
          'This portal is for admins and vendors only. Please use the TezRider mobile app.',
        );
        return;
      }

      Get.offAllNamed(role == 'admin' ? '/admin_home' : '/vendor_home');
    } catch (e) {
      await _deny('Could not load your profile: $e');
    }
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Type your email first, then tap "Forgot password".');
      return;
    }
    try {
      await _db.auth.resetPasswordForEmail(email);
      Get.snackbar('Check your email', 'A password reset link was sent to $email.');
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    }
  }

  // Vendor login uses the app's vendor colours (beige / camel).
  static const _vendorCamel = Color(0xFFA67C52);
  static const _vendorTile = Color(0xFFF1E3C6);
  static const _vendorBorder = Color(0xFFEAE3D2);

  bool get _isVendorRole => _selectedRole == _PortalRole.vendor;

  Color get _roleColor => _isVendorRole ? _vendorCamel : AppColors.roleAdmin;

  List<Color> get _heroGradient => _isVendorRole
      // Same as the app header: dark brown fading into camel.
      ? [Color.lerp(_vendorCamel, Colors.black, 0.55)!, _vendorCamel]
      : const [Color(0xFF0E294B), Color(0xFF1A4B8C), Color(0xFF2563EB)];

  IconData get _roleIcon => _selectedRole == _PortalRole.admin
      ? Icons.admin_panel_settings_rounded
      : Icons.storefront_rounded;

  String get _roleTitle => _selectedRole == _PortalRole.admin ? 'Admin' : 'Vendor';

  String get _roleSubtitle => _selectedRole == _PortalRole.admin
      ? 'Manage platform, orders & users'
      : 'Manage your store & orders';

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(wide ? 24 : 0),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 470 : double.infinity),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(wide ? 30 : 0),
                border: wide ? Border.all(color: AppColors.cardBorder) : null,
                boxShadow: wide
                    ? [
                        BoxShadow(
                          color: _roleColor.withValues(alpha: 0.14),
                          blurRadius: 34,
                          offset: const Offset(0, 14),
                        ),
                      ]
                    : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _heroHeader(),
                  Transform.translate(
                    offset: const Offset(0, -24),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(26, 28, 26, 10),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                      ),
                      child: _formBody(),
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

  Widget _heroHeader() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 38, 24, 52),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _heroGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: InkWell(
              onTap: () => Get.offAllNamed('/'),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_rounded, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Home',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: -30,
            top: -20,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            left: -40,
            bottom: -35,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
                ),
                child: Icon(_roleIcon, color: Colors.white, size: 32),
              ),
              const SizedBox(height: 16),
              const Text(
                'TEZRIDER',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 3.0,
                ),
              ),
              const SizedBox(height: 4),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  _roleSubtitle,
                  key: ValueKey(_selectedRole),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: _isVendorRole ? Colors.white : const Color(0xFFF3F4F6),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: _isVendorRole ? const BorderSide(color: _vendorBorder, width: 1.5) : BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: _isVendorRole ? const BorderSide(color: _vendorBorder, width: 1.5) : BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _roleColor, width: 1.5),
      ),
      prefixIcon: Icon(icon, color: _isVendorRole ? _vendorCamel : AppColors.primary),
      suffixIcon: suffixIcon,
    );
  }

  Widget _fieldLabel(String text) => Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      );

  Widget _formBody() {
    final isVendor = _selectedRole == _PortalRole.vendor;
    final isSignup = _showingVendorSignup;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(isSignup ? 'Registering as' : 'Signing in as'),
        const SizedBox(height: 8),
        _roleDropdown(),
        const SizedBox(height: 8),
        Text(
          isSignup
              ? 'Register your store & submit for admin approval'
              : _roleSubtitle,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 18),
        if (isSignup) ...[
          _fieldLabel('Full Name'),
          const SizedBox(height: 7),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: _inputDecoration(
              hint: 'Your full name',
              icon: Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(height: 16),
        ],
        _fieldLabel('Email Address'),
        const SizedBox(height: 7),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: _inputDecoration(
            hint: 'you@example.com',
            icon: Icons.mail_outline_rounded,
          ),
        ),
        if (isSignup) ...[
          const SizedBox(height: 16),
          _fieldLabel('Phone Number'),
          const SizedBox(height: 7),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: _inputDecoration(
              hint: '+92 3XX-XXXXXXX',
              icon: Icons.phone_outlined,
            ),
          ),
          const SizedBox(height: 16),
          _fieldLabel('CNIC Number'),
          const SizedBox(height: 7),
          TextField(
            controller: _cnic,
            keyboardType: TextInputType.number,
            decoration: _inputDecoration(
              hint: '37400-1234567-9',
              icon: Icons.credit_card_outlined,
            ),
          ),
          const SizedBox(height: 16),
          _fieldLabel('Shop / Store Name'),
          const SizedBox(height: 7),
          TextField(
            controller: _storeName,
            textCapitalization: TextCapitalization.words,
            decoration: _inputDecoration(
              hint: 'e.g. Hot N Spicy',
              icon: Icons.storefront_outlined,
            ),
          ),
        ],
        const SizedBox(height: 16),
        _fieldLabel('Password'),
        const SizedBox(height: 7),
        TextField(
          controller: _pass,
          obscureText: _obscure,
          autofillHints: isSignup
              ? const [AutofillHints.newPassword]
              : const [AutofillHints.password],
          onSubmitted: (_) {
            if (_loading) return;
            if (isSignup) {
              _createVendorAccount();
            } else {
              _login();
            }
          },
          decoration: _inputDecoration(
            hint: isSignup ? 'Min. 6 characters' : '••••••••',
            icon: Icons.lock_outline_rounded,
            suffixIcon: IconButton(
              icon: Icon(
                _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: AppColors.textHint,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        if (!isSignup) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _forgot,
              style: TextButton.styleFrom(foregroundColor: _roleColor),
              child: const Text(
                'Forgot password?',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ),
        ] else
          const SizedBox(height: 10),
        if (_successMsg != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.35)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle_outline_rounded,
                    color: Color(0xFF059669), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _successMsg!,
                    style: const TextStyle(
                      color: Color(0xFF065F46),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.pastelRose,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                        color: AppColors.error, fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _loading ? _roleColor.withValues(alpha: 0.65) : _roleColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: ElevatedButton(
              onPressed: _loading
                  ? null
                  : (isSignup ? _createVendorAccount : _login),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      isSignup
                          ? 'Create Account'
                          : 'Sign in as $_roleTitle',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15),
                    ),
            ),
          ),
        ),
        if (isVendor && !isSignup) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton(
              onPressed: _loading
                  ? null
                  : () => setState(() {
                        _isCreateAccount = true;
                        _error = null;
                        _successMsg = null;
                      }),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: _roleColor,
                side: BorderSide(color: _roleColor, width: 1.5),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                'Create Account',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
          ),
        ],
        if (isVendor && isSignup) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton(
              onPressed: _loading
                  ? null
                  : () => setState(() {
                        _isCreateAccount = false;
                        _error = null;
                      }),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: _roleColor,
                side: BorderSide(color: _roleColor, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                'Already have an account? Sign In',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Divider(height: 1),
        const SizedBox(height: 12),
        Row(
          children: const [
            Icon(Icons.phone_iphone_rounded, size: 15, color: AppColors.textHint),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'Customers and riders: please use the TezRider mobile app.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textHint),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _roleDropdown() {
    return PopupMenuButton<_PortalRole>(
      initialValue: _selectedRole,
      onSelected: (r) => setState(() {
        _selectedRole = r;
        if (r != _PortalRole.vendor) {
          _isCreateAccount = false;
        }
        _error = null;
        _successMsg = null;
      }),
      offset: const Offset(0, 68),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      color: Colors.white,
      elevation: 10,
      constraints: const BoxConstraints(minWidth: 340, maxWidth: 420),
      itemBuilder: (context) => [
        _menuOption(
          role: _PortalRole.admin,
          icon: Icons.admin_panel_settings_rounded,
          color: AppColors.roleAdmin,
          title: 'Admin',
          subtitle: 'Manage platform, orders & users',
        ),
        _menuOption(
          role: _PortalRole.vendor,
          icon: Icons.storefront_rounded,
          color: _vendorCamel,
          title: 'Vendor',
          subtitle: 'Manage your store & orders',
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _isVendorRole ? Colors.white : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isVendorRole ? _vendorBorder : _roleColor.withValues(alpha: 0.22),
            width: _isVendorRole ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _isVendorRole ? _vendorTile : _roleColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_roleIcon, color: _isVendorRole ? _vendorCamel : Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _roleTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    _roleSubtitle,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, color: _roleColor, size: 24),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<_PortalRole> _menuOption({
    required _PortalRole role,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    final selected = _selectedRole == role;
    return PopupMenuItem<_PortalRole>(
      value: role,
      padding: EdgeInsets.zero,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        color: selected ? const Color(0xFFF1F2F4) : Colors.white,
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white, size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
