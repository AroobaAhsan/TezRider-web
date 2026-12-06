import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/cnic_service.dart';
import '../services/document_check_service.dart';
import '../services/profile_media_service.dart';
import '../services/user_lookup.dart';
import '../services/verification_service.dart';
import '../theme/app_theme.dart';
import '../utils/privacy.dart';
import '../widgets/profile/profile_widgets.dart';
import '../widgets/profile/document_status_card.dart';
import 'vendor/vendor_store_settings_screen.dart';

class AccountVerificationScreen extends StatefulWidget {
  const AccountVerificationScreen({super.key});

  @override
  State<AccountVerificationScreen> createState() => _AccountVerificationScreenState();
}

class _AccountVerificationScreenState extends State<AccountVerificationScreen> {
  final _db = Supabase.instance.client;
  final _cnicService = CnicService();

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _cnic = TextEditingController();
  final _address = TextEditingController();
  final _emergency = TextEditingController();
  final _vehicleReg = TextEditingController();
  final _vehicleModel = TextEditingController();
  final _vehicleColor = TextEditingController();
  final _storeDescription = TextEditingController();
  final _licenceNumber = TextEditingController();
  DateTime? _licenceExpiry;
  String? _licenceDocPath;
  final _businessContact = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  dynamic _userId;
  String _role = 'rider';
  String _email = '';
  String? _photoUrl;
  String? _cnicFrontPath;
  String? _cnicBackPath;
  DateTime? _cnicExpiry;
  String? _vehicleType;
  String? _vehicleDocPath;
  Map<String, dynamic>? _vendorRow;
  String? _logoUrl;
  String _storeCategory = 'General';
  VerificationInfo? _info;

  Map<String, String> _savedVehicle = const {};

  bool get _vehicleSubmitted {
    final st = _info?.status;
    return st == AccountVerificationStatus.pending || st == AccountVerificationStatus.approved;
  }

  bool _locked(String key) => _vehicleSubmitted && (_savedVehicle[key] ?? '').isNotEmpty;

  static const _vehicleTypes = ['Motorbike', 'Scooter', 'Car', 'Rickshaw', 'Loader'];
  static const _storeCategories = ['General', 'Food', 'Grocery', 'Pharmacy', 'Ice Cream', 'Thrift', 'Preloved', 'Tailoring'];

  bool get _isRider => _role == 'rider';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _cnic, _address, _emergency, _vehicleReg, _vehicleModel, _vehicleColor, _storeDescription, _businessContact, _licenceNumber]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final u = await UserLookup.current(columns: '*');
      if (u == null) throw Exception('Account not found. Please sign in again.');
      _userId = u['id'];
      _role = (u['role'] ?? 'rider').toString();
      _email = (u['email'] ?? '').toString();
      _name.text = (u['name'] ?? '').toString();
      _phone.text = (u['phone'] ?? '').toString();
      _cnic.text = (u['cnic'] ?? '').toString();
      _initialCnic = _cnic.text.trim().isEmpty ? '' : Privacy.formatCnic(_cnic.text);
      _address.text = (u['residential_address'] ?? '').toString();
      _emergency.text = (u['emergency_contact'] ?? '').toString();
      _photoUrl = u['profile_image']?.toString();
      _cnicFrontPath = u['cnic_front_path']?.toString();
      _cnicBackPath = u['cnic_back_path']?.toString();
      _cnicExpiry = DateTime.tryParse((u['cnic_expiry'] ?? '').toString());

      if (_isRider) {
        try {
          final r = await _db
              .from('riders')
              .select('*')
              .eq('userid', _userId)
              .limit(1)
              .maybeSingle();
          _vehicleType = r?['vehicle_type']?.toString();
          _vehicleReg.text = (r?['vehicle_registration'] ?? '').toString();
          _vehicleModel.text = (r?['vehicle_model'] ?? '').toString();
          _vehicleColor.text = (r?['vehicle_color'] ?? '').toString();
          _savedVehicle = {
            'type': (_vehicleType ?? '').trim(),
            'reg': _vehicleReg.text.trim(),
            'model': _vehicleModel.text.trim(),
            'color': _vehicleColor.text.trim(),
          };
          _vehicleDocPath = r?['vehicle_doc_path']?.toString();
          _licenceNumber.text = (r?['licence_number'] ?? '').toString();
          _licenceExpiry = DateTime.tryParse((r?['licence_expiry'] ?? '').toString());
          _licenceDocPath = r?['licence_doc_path']?.toString();
        } catch (_) {}
      } else {
        try {
          _vendorRow = await _db.from('vendors').select('*').eq('user_id', _userId).maybeSingle();
          _storeDescription.text = (_vendorRow?['description'] ?? '').toString();
          _businessContact.text = (_vendorRow?['business_contact'] ?? '').toString();
          _logoUrl = _vendorRow?['logo_url']?.toString();
          final cat = _vendorRow?['category']?.toString();
          if (cat != null && _storeCategories.contains(cat)) _storeCategory = cat;
        } catch (_) {}
      }
      _info = await VerificationService.load();
    } catch (e) {
      _loadError = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<String?> _uploadPhoto(PickedImage img, {bool logo = false}) async {
    final res = await ProfileMediaService.uploadPublicImage(
      userId: _userId,
      bytes: img.bytes,
      fileName: img.name,
      kind: logo ? 'store_logo' : 'avatar',
    );
    if (!res.ok) return res.error;
    try {
      if (logo) {
        await _saveVendorRow({'logo_url': res.value});
        await ProfileMediaService.removePublicImage(_logoUrl);
        setState(() => _logoUrl = res.value);
      } else {
        await _db.from('users').update({'profile_image': res.value}).eq('id', _userId);
        await ProfileMediaService.removePublicImage(_photoUrl);
        setState(() => _photoUrl = res.value);
      }
      return null;
    } catch (e) {
      return 'The picture was uploaded but could not be saved to your profile. Please try again.';
    }
  }

  Future<bool> _confirmReverification() async {
    if (_info?.status != AccountVerificationStatus.approved) return true;
    final ok = await Get.dialog<bool>(AlertDialog(
      title: Text('Re-verification needed'.tr),
      content: Text(
          'Changing your CNIC details sends your account back for admin review. You will not be able to work until it is approved again.'.tr),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: Text('Cancel'.tr)),
        FilledButton(onPressed: () => Get.back(result: true), child: Text('Continue'.tr)),
      ],
    ));
    return ok == true;
  }

  bool _docLocked(String type) => _info?.document(type)?.canReplace == false;

  Future<void> _requestReplacement(String type) async {
    final doc = _info?.document(type);
    final reasonCtrl = TextEditingController();
    final send = await Get.dialog<bool>(AlertDialog(
      title: Text('${doc?.label ?? 'Document'} is verified'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(doc?.expiresOn != null
            ? 'It can be renewed after it expires on ${DateFormat('dd MMM yyyy').format(doc!.expiresOn!)}. '
                'If it was lost, damaged or legally replaced, ask Admin to allow a replacement.'
            : 'If it was lost, damaged or legally replaced, ask Admin to allow a replacement.'),
        const SizedBox(height: 10),
        TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: InputDecoration(labelText: 'Reason'.tr, border: OutlineInputBorder()),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: Text('Cancel'.tr)),
        FilledButton(onPressed: () => Get.back(result: true), child: Text('Send request'.tr)),
      ],
    ));
    if (send != true) return;
    final (ok, msg) = await VerificationService.requestReplacement(type, reasonCtrl.text.trim());
    _toast(msg);
    if (ok) {
      _info = await VerificationService.load();
      if (mounted) setState(() {});
    }
  }

  Future<void> _pickCnic(String side) async {
    if (_docLocked('cnic')) return _requestReplacement('cnic');
    if (!await _confirmReverification()) return;
    if (!mounted) return;
    final img = await pickImageWithPreview(context,
        title: 'CNIC $side side', maxBytes: ProfileMediaService.maxDocumentBytes);
    if (img == null) return;
    setState(() => _saving = true);
    try {
      final check = await _cnicService.verifyImage(bytes: img.bytes, fileName: img.name, side: side);
      if (check.status == CnicCheckStatus.rejected) {
        _toast(check.message ?? 'This picture could not be accepted as a CNIC.');
        return;
      }
      if (side == 'front' && check.number != null && VerificationService.isValidCnic(_cnic.text) &&
          check.number != _cnic.text.replaceAll(RegExp(r'\D'), '')) {
        _toast('The CNIC number on the card does not match the number you entered.');
        return;
      }
      final up = await ProfileMediaService.uploadPrivateDocument(
          userId: _userId, bytes: img.bytes, fileName: img.name, kind: 'cnic_$side');
      if (!up.ok) {
        _toast(up.error!);
        return;
      }
      await _db.from('users').update({'cnic_${side}_path': up.value}).eq('id', _userId);
      setState(() => side == 'front' ? _cnicFrontPath = up.value : _cnicBackPath = up.value);
      _toast('CNIC $side saved privately.');
      _info = await VerificationService.load();
    } catch (e) {
      _toast('Could not save the CNIC $side. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDocument(String kind) async {
    if (kind == 'licence_doc' && _docLocked('driving_licence')) return _requestReplacement('driving_licence');
    // The number is needed first so the photo can be matched against it.
    if (kind == 'vehicle_doc' && !VerificationService.isValidPlate(_vehicleReg.text)) {
      _toast('Enter your vehicle number plate first, then upload the registration document.');
      return;
    }
    if (kind == 'licence_doc' && _licenceNumber.text.trim().length < 5) {
      _toast('Enter your driving licence number first, then upload the licence photo.');
      return;
    }
    final img = await pickImageWithPreview(context,
        title: kind == 'vehicle_doc'
            ? 'Vehicle registration document'
            : (kind == 'licence_doc' ? 'Driving licence' : 'Business registration document'),
        maxBytes: ProfileMediaService.maxDocumentBytes);
    if (img == null) return;
    setState(() => _saving = true);

    // Automatic first check: is this really the document, is it readable,
    // and does the number on it match what was entered? (Admin still reviews.)
    if (kind == 'vehicle_doc' || kind == 'licence_doc') {
      final isVehicle = kind == 'vehicle_doc';
      final check = await DocumentCheckService.check(
        type: isVehicle ? 'vehicle_registration' : 'driving_licence',
        bytes: img.bytes,
        fileName: img.name,
        enteredNumber: isVehicle ? _vehicleReg.text : _licenceNumber.text,
      );
      if (check.status == DocCheckStatus.rejected) {
        if (mounted) setState(() => _saving = false);
        await Get.dialog(AlertDialog(
          title: Text('Document not accepted'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
          content: Text(check.message ?? 'Please upload a clear photo of the correct document.'),
          actions: [TextButton(onPressed: () => Get.back(), child: Text('OK'.tr))],
        ));
        return;
      }
      if (!isVehicle && check.expiry != null) {
        if (check.expiry!.isBefore(DateTime.now())) {
          if (mounted) setState(() => _saving = false);
          _toast('This driving licence expired on ${DateFormat('dd MMM yyyy').format(check.expiry!)}. Please upload your renewed licence.');
          return;
        }
        _licenceExpiry ??= check.expiry; // fill the date printed on the card
      }
    }

    final up = await ProfileMediaService.uploadPrivateDocument(
        userId: _userId, bytes: img.bytes, fileName: img.name, kind: kind);
    try {
      if (!up.ok) {
        _toast(up.error!);
        return;
      }
      if (kind == 'vehicle_doc') {
        await _saveRiderRow({'vehicle_doc_path': up.value});
        setState(() => _vehicleDocPath = up.value);
      } else if (kind == 'licence_doc') {
        await _saveRiderRow({'licence_doc_path': up.value});
        setState(() => _licenceDocPath = up.value);
        _info = await VerificationService.load();
      }
      _toast('Document saved privately.');
    } on PostgrestException catch (e) {
      _toast(e.message.contains('licence_')
          ? 'The database is not set up for driving licences yet. Ask the admin to run '
              'migrations/verification_documents_and_settlement_migration.sql.'
          : 'The document was uploaded but could not be saved. Please try again.');
    } catch (_) {
      _toast('The document was uploaded but could not be saved. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveRiderRow(Map<String, dynamic> fields) async {
    final updated = await _db.from('riders').update(fields).eq('userid', _userId).select('id');
    if ((updated as List).isEmpty) {
      await _db.from('riders').insert({'userid': _userId, ...fields});
    }
  }

  Future<void> _saveVendorRow(Map<String, dynamic> fields) async {
    final storeName = (_vendorRow?['store_name'] ?? _name.text).toString().trim();
    await _db.from('vendors').upsert({
      'user_id': _userId,
      'store_name': storeName.isEmpty ? 'My Store' : storeName,
      ...fields,
    }, onConflict: 'user_id');
    _vendorRow = {...?_vendorRow, ...fields};
  }

  String? _validate() {
    if (_isRider && _vehicleReg.text.trim().isNotEmpty && !VerificationService.isValidPlate(_vehicleReg.text)) {
      return 'Enter a valid vehicle number plate (e.g. LEA-1234).';
    }
    if (_name.text.trim().length < 3) return 'Enter your full legal name.';
    if (!RegExp(r'^[0-9+\-\s]{10,16}$').hasMatch(_phone.text.trim())) return 'Enter a valid phone number.';
    if (_cnic.text.trim().isNotEmpty && !Privacy.isValidCnic(_cnic.text)) return 'CNIC must have 13 digits.';
    if (_isRider && _emergency.text.trim().isNotEmpty &&
        !RegExp(r'^[0-9+\-\s]{10,16}$').hasMatch(_emergency.text.trim())) {
      return 'Enter a valid emergency contact number.';
    }
    if (_cnicExpiry != null && _cnicExpiry!.isBefore(DateTime.now())) {
      return 'Your CNIC has expired. Please renew it before applying.';
    }
    return null;
  }

  Future<bool> _save({bool quiet = false}) async {
    final error = _validate();
    if (error != null) {
      _toast(error);
      return false;
    }
    setState(() => _saving = true);
    try {
      // Riders and vendors both provide a CNIC (admin requirement).
      final cnicChanged = !_docLocked('cnic') &&
          _cnic.text.trim().isNotEmpty && Privacy.formatCnic(_cnic.text) != (_initialCnic ?? '');
      if (cnicChanged && !await _confirmReverification()) return false;
      final cnicLocked = _docLocked('cnic');
      await _db.from('users').update({
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        if (!cnicLocked && _cnic.text.trim().isNotEmpty) 'cnic': Privacy.formatCnic(_cnic.text),
        if (!cnicLocked) 'cnic_expiry': _cnicExpiry == null ? null : DateFormat('yyyy-MM-dd').format(_cnicExpiry!),
        if (_isRider) 'residential_address': _address.text.trim(),
        if (_isRider) 'emergency_contact': _emergency.text.trim(),
      }).eq('id', _userId);

      if (_isRider) {
        final vehicle = <String, dynamic>{
          'vehicle_type': _vehicleType,
          'vehicle_registration': _vehicleReg.text.trim().toUpperCase(),
          'vehicle_model': _vehicleModel.text.trim(),
          if (!_docLocked('driving_licence')) ...{
            'licence_number': _licenceNumber.text.trim().toUpperCase(),
            'licence_expiry': _licenceExpiry == null ? null : DateFormat('yyyy-MM-dd').format(_licenceExpiry!),
          },
        };
        try {
          await _saveRiderRow({...vehicle, 'vehicle_color': _vehicleColor.text.trim()});
        } on PostgrestException catch (e) {
          if (e.message.contains('licence_')) {
            // Database is missing the licence columns: save everything else
            // and say exactly what the admin must run.
            vehicle.remove('licence_number');
            vehicle.remove('licence_expiry');
            try {
              await _saveRiderRow({...vehicle, 'vehicle_color': _vehicleColor.text.trim()});
            } on PostgrestException catch (e2) {
              if (!e2.message.contains('vehicle_color')) rethrow;
              await _saveRiderRow(vehicle);
            }
            Get.snackbar('Driving licence not saved'.tr,
                'The database is not set up for driving licences yet. Ask the admin to run '
                        'migrations/verification_documents_and_settlement_migration.sql. Your other details were saved.'
                    .tr,
                duration: const Duration(seconds: 6));
          } else {
            if (!e.message.contains('vehicle_color')) rethrow;
            await _saveRiderRow(vehicle);
            Get.snackbar('Vehicle colour not saved'.tr,
                'Ask the admin to run migrations/rider_vehicle_color_migration.sql. Your other details were saved.'.tr);
          }
        }
      } else {
        await _saveVendorRow({
          'description': _storeDescription.text.trim(),
          'category': _storeCategory,
          'business_contact': _businessContact.text.trim(),
        });
      }
      _initialCnic = Privacy.formatCnic(_cnic.text);
      _info = await VerificationService.load();
      if (!quiet) _toast('Profile saved.');
      return true;
    } on PostgrestException catch (e) {
      _toast(e.code == '23505' ? 'This CNIC is already registered to another account.' : 'Could not save: ${e.message}');
      return false;
    } catch (e) {
      _toast('Could not save your profile. Check your connection and try again.');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _initialCnic;

  Future<void> _submit() async {
    if (!await _save(quiet: true)) return;
    setState(() => _saving = true);
    final (ok, message, missing) = await VerificationService.submit();
    _info = await VerificationService.load();
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      await Get.dialog(AlertDialog(
        icon: const Icon(Icons.verified_user_rounded, color: AppColors.success, size: 40),
        title: Text('Submitted for review'.tr),
        content: Text(message),
        actions: [FilledButton(onPressed: () => Get.back(), child: Text('OK'.tr))],
      ));
    } else {
      Get.dialog(AlertDialog(
        title: Text('Not submitted yet'.tr),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(message),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final m in missing) Text('•  ${VerificationService.labelFor(m)}'),
          ],
        ]),
        actions: [TextButton(onPressed: () => Get.back(), child: Text('OK'.tr))],
      ));
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  List<ProfileChecklistItem> get _checklist => _isRider
      ? VerificationService.riderChecklist(
          name: _name.text,
          phone: _phone.text,
          hasPhoto: (_photoUrl ?? '').isNotEmpty,
          cnic: _cnic.text,
          hasCnicFront: (_cnicFrontPath ?? '').isNotEmpty,
          hasCnicBack: (_cnicBackPath ?? '').isNotEmpty,
          residentialAddress: _address.text,
          emergencyContact: _emergency.text,
          vehicleType: _vehicleType,
          vehicleRegistration: _vehicleReg.text,
          vehicleModel: _vehicleModel.text,
          vehicleColor: _vehicleColor.text,
        )
      : VerificationService.vendorChecklist(
          name: _name.text,
          phone: _phone.text,
          hasOwnerPhoto: (_photoUrl ?? '').isNotEmpty,
          storeName: _vendorRow?['store_name']?.toString(),
          storeAddress: _vendorRow?['address']?.toString(),
          hasStoreLocation: _vendorRow?['latitude'] != null && _vendorRow?['longitude'] != null,
          cnic: _cnic.text,
          hasCnicFront: (_cnicFrontPath ?? '').isNotEmpty,
          hasCnicBack: (_cnicBackPath ?? '').isNotEmpty,
        );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        title: Text(_isRider ? 'Rider Profile & Verification' : 'Store Owner Verification'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.error),
                      const SizedBox(height: 8),
                      Text(_loadError!, textAlign: TextAlign.center),
                      TextButton(onPressed: _load, child: Text('Retry'.tr)),
                    ]),
                  ),
                )
              : AbsorbPointer(
                  absorbing: _saving,
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                      children: [
                        if (_saving) const LinearProgressIndicator(),
                        _statusBanner(),
                        const SizedBox(height: 14),
                        if ((_info?.documents ?? const []).isNotEmpty) ...[
                          DocumentStatusCard(info: _info!),
                          const SizedBox(height: 14),
                        ],
                        ProfileCompletionCard(items: _checklist, title: 'Verification checklist'.tr),
                        const SizedBox(height: 14),
                        _section('Profile picture', [
                          Center(
                            child: ProfileAvatarPicker(
                              imageUrl: _photoUrl,
                              displayName: _name.text,
                              required: true,
                              onUpload: (img) => _uploadPhoto(img),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: Text('A clear photo of your face (no sunglasses or caps). Mandatory.'.tr,
                                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          ),
                        ]),
                        _section(_isRider ? 'Personal information' : 'Owner information', [
                          _field(_name, _isRider ? 'Full legal name (as on CNIC)' : 'Owner full name', Icons.badge_outlined),
                          _readonly(Icons.email_outlined, 'Email', _email),
                          _field(_phone, 'Phone number', Icons.phone_outlined, keyboard: TextInputType.phone),
                          if (_isRider) ...[
                            _field(_address, 'Residential address', Icons.home_outlined, lines: 2),
                            _field(_emergency, 'Emergency contact number', Icons.contact_phone_outlined,
                                keyboard: TextInputType.phone),
                          ],
                          if (!_isRider)
                            _field(_businessContact, 'Business contact (phone / email)', Icons.business_center_outlined),
                        ]),
                        _section('CNIC (kept private)', [
                          if (_docLocked('cnic'))
                            _lockedNote('Your CNIC is verified. It can be renewed after it expires, or tap a CNIC image to request a replacement.'),
                          _field(_cnic, 'CNIC number (13 digits)', Icons.credit_card_rounded,
                              keyboard: TextInputType.number, readOnly: _docLocked('cnic')),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.event_rounded),
                            title: Text(_cnicExpiry == null
                                ? 'CNIC expiry date (if printed on the card)'
                                : 'Expires ${DateFormat('dd MMM yyyy').format(_cnicExpiry!)}'),
                            trailing: const Icon(Icons.edit_calendar_rounded),
                            onTap: _docLocked('cnic') ? null : () async {
                              final d = await showDatePicker(
                                context: context,
                                initialDate: _cnicExpiry ?? DateTime.now().add(const Duration(days: 365)),
                                firstDate: DateTime.now().subtract(const Duration(days: 3650)),
                                lastDate: DateTime.now().add(const Duration(days: 365 * 15)),
                              );
                              if (d != null) setState(() => _cnicExpiry = d);
                            },
                          ),
                          Row(children: [
                            Expanded(
                              child: DocumentImageTile(
                                label: 'CNIC front'.tr,
                                required: true,
                                storedPath: _cnicFrontPath,
                                onPick: () => _pickCnic('front'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DocumentImageTile(
                                label: 'CNIC back'.tr,
                                required: true,
                                storedPath: _cnicBackPath,
                                onPick: () => _pickCnic('back'),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 6),
                          Text('Only you and Tez Rider admins can see these images. Make sure all text is readable.'.tr,
                              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                        ]),
                        if (_isRider) ...[_vehicleSection(), _licenceSection()] else _storeSection(),
                        const SizedBox(height: 8),
                        _actions(),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _statusBanner() {
    final info = _info;
    final status = info?.status ?? AccountVerificationStatus.incomplete;
    final text = switch (status) {
      AccountVerificationStatus.approved => 'Your account is verified. You can work normally.',
      AccountVerificationStatus.pending => 'Your documents are with our team for review. We will notify you when it is done.',
      AccountVerificationStatus.rejected =>
        'Not approved: ${info?.rejectionReason ?? 'see notifications'}. Please fix the details below and resubmit.',
      AccountVerificationStatus.expired =>
        'A document has expired. Upload the renewed document below; you can receive orders again after it is verified.',
      AccountVerificationStatus.suspended =>
        'Your account is suspended${info?.blockedReason != null ? ': ${info!.blockedReason}' : ''}. Please contact support.',
      AccountVerificationStatus.incomplete =>
        'Complete every required item, then submit for verification. You cannot ${_isRider ? 'go online' : 'receive orders'} until an admin approves you.',
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: status.color.withValues(alpha: 0.3)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(status.icon, color: status.color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            VerificationStatusBadge(status: status),
            const SizedBox(height: 6),
            Text(text, style: const TextStyle(fontSize: 13, height: 1.35)),
          ]),
        ),
      ]),
    );
  }

  Widget _lockedNote(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          const Icon(Icons.lock_rounded, size: 16, color: AppColors.success),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))),
        ]),
      );

  Widget _licenceSection() {
    final locked = _docLocked('driving_licence');
    return _section('Driving licence', [
      if (locked)
        _lockedNote('Your driving licence is verified. It can be renewed after it expires, or tap the image to request a replacement.'),
      _field(_licenceNumber, 'Driving licence number *', Icons.badge_outlined,
          readOnly: locked, caps: TextCapitalization.characters),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_rounded),
        title: Text(_licenceExpiry == null
            ? 'Licence expiry date (if printed)'
            : 'Expires ${DateFormat('dd MMM yyyy').format(_licenceExpiry!)}'),
        trailing: const Icon(Icons.edit_calendar_rounded),
        onTap: locked
            ? null
            : () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _licenceExpiry ?? DateTime.now().add(const Duration(days: 365)),
                  firstDate: DateTime.now().subtract(const Duration(days: 3650)),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 15)),
                );
                if (d != null) setState(() => _licenceExpiry = d);
              },
      ),
      DocumentImageTile(
        label: 'Driving licence image'.tr,
        required: true,
        storedPath: _licenceDocPath,
        onPick: () => _pickDocument('licence_doc'),
      ),
    ]);
  }

  Widget _vehicleSection() {
    final status = _info?.status;
    final rejected = status == AccountVerificationStatus.rejected;
    final plateOk = _vehicleReg.text.trim().isEmpty || VerificationService.isValidPlate(_vehicleReg.text);
    return _section('Vehicle information', [
      if (_vehicleSubmitted && _savedVehicle.values.any((v) => v.isNotEmpty))
        _vehicleNote(
          Icons.lock_rounded,
          status == AccountVerificationStatus.approved
              ? 'Your vehicle details are approved and locked. Contact Tez Rider support if they need to change.'
              : 'Your vehicle details were submitted and are locked while the admin reviews them.',
          AppColors.info,
        )
      else if (rejected)
        _vehicleNote(
          Icons.edit_note_rounded,
          'Correction requested${(_info?.rejectionReason ?? '').isNotEmpty ? ': ${_info!.rejectionReason}' : ''}. '
          'Update your vehicle details and submit again.',
          AppColors.warning,
        ),
      DropdownButtonFormField<String>(
        initialValue: _vehicleTypes.contains(_vehicleType) ? _vehicleType : null,
        items: _vehicleTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
        onChanged: _locked('type') ? null : (v) => setState(() => _vehicleType = v),
        decoration: _dec('Vehicle type *', Icons.two_wheeler_rounded),
      ),
      const SizedBox(height: 12),
      _field(_vehicleReg, 'Number plate * (e.g. LEA-1234)', Icons.confirmation_number_outlined,
          readOnly: _locked('reg'), caps: TextCapitalization.characters),
      if (!plateOk)
        Padding(
          padding: EdgeInsetsDirectional.only(start: 4, bottom: 8),
          child: Text('Enter a valid number plate (letters and numbers, e.g. LEA-1234).'.tr,
              style: TextStyle(color: AppColors.error, fontSize: 12)),
        ),
      _field(_vehicleModel, 'Vehicle model * (e.g. Honda CD 70, 2021)', Icons.directions_car_outlined,
          readOnly: _locked('model')),
      _field(_vehicleColor, 'Vehicle colour * (e.g. Red)', Icons.palette_outlined, readOnly: _locked('color')),
      DocumentImageTile(
        label: 'Vehicle registration document'.tr,
        required: false,
        storedPath: _vehicleDocPath,
        onPick: () {
          if (_vehicleSubmitted && (_vehicleDocPath ?? '').isNotEmpty) {
            Get.snackbar('Locked'.tr, 'Submitted documents can only be replaced after the admin requests a correction.'.tr);
            return;
          }
          _pickDocument('vehicle_doc');
        },
      ),
    ]);
  }

  Widget _vehicleNote(IconData icon, String text, Color color) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.35))),
        ]),
      );

  Widget _storeSection() {
    final hasLocation = _vendorRow?['latitude'] != null;
    return _section('Store & business', [
      Row(children: [
        ProfileAvatarPicker(
          imageUrl: _logoUrl,
          displayName: (_vendorRow?['store_name'] ?? 'Store').toString(),
          size: 72,
          onUpload: (img) => _uploadPhoto(img, logo: true),
          onRemove: () async {
            try {
              await _saveVendorRow({'logo_url': null});
              await ProfileMediaService.removePublicImage(_logoUrl);
              setState(() => _logoUrl = null);
              return null;
            } catch (_) {
              return 'Could not remove the logo.';
            }
          },
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((_vendorRow?['store_name'] ?? 'Store name not set').toString(),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text((_vendorRow?['address'] ?? 'Address not set').toString(),
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            Text(hasLocation ? 'Location on map: set' : 'Location on map: not set',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                    color: hasLocation ? AppColors.success : AppColors.error)),
          ]),
        ),
      ]),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () async {
          await Get.to(() => const VendorStoreSettingsScreen());
          _load();
        },
        icon: const Icon(Icons.store_mall_directory_rounded),
        label: Text('Store name, address, map location & hours'.tr),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: _storeCategory,
        items: _storeCategories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
        onChanged: (v) => setState(() => _storeCategory = v ?? 'General'),
        decoration: _dec('Store category', Icons.category_outlined),
      ),
      const SizedBox(height: 12),
      _field(_storeDescription, 'Store description', Icons.description_outlined, lines: 3),
    ]);
  }

  Widget _actions() {
    final status = _info?.status ?? AccountVerificationStatus.incomplete;
    final canSubmit = status == AccountVerificationStatus.incomplete || status == AccountVerificationStatus.rejected ||
        status == AccountVerificationStatus.pending;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      OutlinedButton.icon(
        onPressed: _saving ? null : () => _save(),
        icon: const Icon(Icons.save_outlined),
        label: Text('Save changes'.tr),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
      ),
      if (canSubmit) ...[
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.verified_user_rounded),
          label: Text(status == AccountVerificationStatus.rejected
              ? 'Resubmit for verification'
              : (status == AccountVerificationStatus.pending ? 'Update submission' : 'Submit for verification')),
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary, minimumSize: const Size.fromHeight(52)),
        ),
      ],
    ]);
  }

  Widget _section(String title, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 12),
          ...children,
        ]),
      );

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        filled: true,
        fillColor: const Color(0xFFF8F9FA),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  Widget _field(TextEditingController c, String label, IconData icon,
          {TextInputType? keyboard, int lines = 1, bool readOnly = false, TextCapitalization caps = TextCapitalization.none}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          minLines: lines,
          maxLines: lines,
          readOnly: readOnly,
          textCapitalization: caps,
          onChanged: (_) => setState(() {}),
          decoration: _dec(label, readOnly ? Icons.lock_outline_rounded : icon).copyWith(
            filled: readOnly ? true : null,
            fillColor: readOnly ? AppColors.bgSection : null,
          ),
        ),
      );

  Widget _readonly(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InputDecorator(
          decoration: _dec(label, icon),
          child: Text(value.isEmpty ? '—' : value),
        ),
      );
}
