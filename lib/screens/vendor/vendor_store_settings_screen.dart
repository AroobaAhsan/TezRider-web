import 'package:flutter/material.dart';

import '../../services/user_lookup.dart';

import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_theme.dart';
import '../../utils/value_parsing.dart';
import 'widgets/settings_form.dart';
import '../../utils/store_time.dart';
import '../../controllers/vendor_controller.dart';
import '../../widgets/errand_location_picker_sheet.dart';

/// Store Settings: shop name, address, map location, open/closed, opening hours and
/// delivery radius. Pops with the saved store name so the dashboard header can update.
class VendorStoreSettingsScreen extends StatefulWidget {
  const VendorStoreSettingsScreen({super.key});
  @override
  State<VendorStoreSettingsScreen> createState() => _VendorStoreSettingsScreenState();
}

class _VendorStoreSettingsScreenState extends State<VendorStoreSettingsScreen> {
  final _db = Supabase.instance.client;
  final _name = TextEditingController();
  final _addr = TextEditingController();

  bool _loading = true, _saving = false, _locating = false;
  bool _open = true;
  String _openT = '09:00', _closeT = '23:00';
  double _radius = 10;
  double? _lat, _lng;
  dynamic _id;
  String? _msg;
  bool _msgOk = false;
  bool _hoursAvailable = true;

  /// What the store sells (same list as the app). Tailoring also creates the
  /// shop profile customers book stitching from.
  String _storeCategory = 'General';
  static const _storeCategories = [
    'General', 'Food', 'Grocery', 'Pharmacy', 'Ice Cream', 'Thrift', 'Preloved', 'Tailoring',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _addr.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final email = _db.auth.currentUser?.email;
      if (email == null) throw 'You are not signed in.';
      final base = await UserLookup.byEmail(email, columns: 'id');
      if (base == null) throw 'Your account record was not found.';
      _id = base['id'];

      try {
        final u = await _db
            .from('users')
            .select('is_store_open, opening_time, closing_time, delivery_radius_km')
            .eq('id', _id)
            .maybeSingle();
        if (u != null) {
          _open = u['is_store_open'] != false;
          _openT = (u['opening_time'] ?? '09:00').toString();
          _closeT = (u['closing_time'] ?? '23:00').toString();
          final r = u['delivery_radius_km'];
          _radius = asDouble(r, 10).clamp(1, 50).toDouble();
        }
      } catch (_) {
        _hoursAvailable = false; // phase 3 columns not installed
      }

      final v = await _db.from('vendors').select('*').eq('user_id', _id).maybeSingle();
      final cat = (v?['category'] ?? v?['store_type'] ?? v?['store_category'])?.toString();
      if (cat != null && _storeCategories.contains(cat)) _storeCategory = cat;
      _name.text = (v?['store_name'] ?? '').toString();
      _addr.text = (v?['address'] ?? '').toString();
      _lat = (v?['latitude'] as num?)?.toDouble();
      _lng = (v?['longitude'] as num?)?.toDouble();
    } catch (e) {
      _msg = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pickTime(bool opening) async {
    final p = await showTimePicker(context: context, initialTime: parseStoreTime(opening ? _openT : _closeT));
    if (p != null) setState(() => opening ? _openT = formatStoreTime(p) : _closeT = formatStoreTime(p));
  }

  /// Search an address or drop a pin on the map (same picker as the app).
  Future<void> _pickOnMap() async {
    final picked = await ErrandLocationPickerSheet.pick(
      context,
      title: 'Store Location',
      initial: (_lat != null && _lng != null)
          ? PickedErrandLocation(address: _addr.text.trim(), lat: _lat!, lng: _lng!)
          : null,
      accentColor: AppColors.primary,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lat = picked.lat;
      _lng = picked.lng;
      if (_addr.text.trim().isEmpty) _addr.text = picked.address;
      _msg = 'Location selected. Tap Save to keep it.';
      _msgOk = true;
    });
  }

  Future<void> _useLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw 'Location is turned off on this device.';
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw 'Location permission was denied. Allow it in the browser/site settings.';
      }
      final pos = await Geolocator.getCurrentPosition();
      _lat = pos.latitude;
      _lng = pos.longitude;
    } catch (e) {
      _msg = 'Could not get location: $e';
      _msgOk = false;
    }
    if (mounted) setState(() => _locating = false);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    setState(() {
      _msg = null;
      _msgOk = false;
    });
    if (name.isEmpty) return setState(() => _msg = 'Store name cannot be empty.');
    setState(() => _saving = true);
    try {
      await _db.from('vendors').upsert({
        'user_id': _id,
        'store_name': name,
        'address': _addr.text.trim(),
        'latitude': _lat,
        'longitude': _lng,
        'is_active': true,
      }, onConflict: 'user_id');

      try {
        await _db.from('vendors').update({'category': _storeCategory}).eq('user_id', _id);
      } catch (_) {}
      try {
        await _db.from('users').update({'store_type': _storeCategory}).eq('id', _id);
      } catch (_) {}
      if (_storeCategory == 'Tailoring') {
        try {
          await _db.from('tailoring_vendor_profiles').upsert({
            'vendor_id': _id,
            'shop_name': name,
            'address': _addr.text.trim(),
            'is_active': _open,
          }, onConflict: 'vendor_id');
        } catch (_) {}
      }
      if (Get.isRegistered<VendorController>()) {
        Get.find<VendorController>().detectStoreKinds();
      }

      String note = '';
      if (_hoursAvailable) {
        try {
          final rows = await _db
              .from('users')
              .update({
                'is_store_open': _open,
                'opening_time': _openT,
                'closing_time': _closeT,
                'delivery_radius_km': _radius,
              })
              .eq('id', _id)
              .select('id');
          if (rows.isEmpty) note = ' (open/closed and hours could not be saved)';
        } catch (_) {
          note = ' (open/closed and hours could not be saved)';
        }
      }
      try {
        await _db.from('users').update({'store_name': name}).eq('id', _id); // keeps the admin approval card in sync
      } catch (_) {
        /* column may not exist */
      }

      if (_lat == null) note += ' Tip: set your store location so riders can be matched.';
      _msgOk = true;
      _msg = 'Saved.$note';
      Get.snackbar(
        'Saved',
        'Your store settings were updated.',
        backgroundColor: AppColors.success,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
      if (mounted) {
        setState(() => _saving = false);
        Get.back(result: name);
        return;
      }
    } catch (e) {
      _msg = 'Could not save: ${e is PostgrestException ? e.message : e}';
    }
    if (mounted) setState(() => _saving = false);
  }

  InputDecoration _dec(String label, IconData icon, {String? hint}) => settingsInputDecoration(label, icon, hint: hint);

  Widget _card(String title, List<Widget> children) => SettingsSectionCard(title: title, children: children);

  @override
  Widget build(BuildContext context) {
    return VendorSettingsScaffold(
      title: 'Store Settings',
      loading: _loading,
      children: [
        _card('Shop details', [
          TextField(
            controller: _name,
            decoration: _dec('Shop / Store name', Icons.storefront_outlined, hint: 'e.g. Hot N Spicy'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _storeCategory,
            decoration: _dec('Store Category', Icons.category_outlined),
            items: _storeCategories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (v) {
              if (v != null) setState(() => _storeCategory = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addr,
            decoration: _dec('Store address', Icons.location_on_outlined, hint: 'e.g. Shop 4, G-8 Markaz, Islamabad'),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _lat != null ? AppColors.primarySurface : AppColors.bgSection,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _lat != null ? Icons.check_circle_rounded : Icons.my_location_rounded,
                  size: 18,
                  color: _lat != null ? AppColors.success : AppColors.textHint,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _lat != null
                        ? 'Location set (${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)})'
                        : 'Store location not set - riders cannot be matched',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _pickOnMap,
              icon: const Icon(Icons.map_rounded, size: 18),
              label: const Text('Search or pick on map'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _locating ? null : _useLocation,
              icon: _locating
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location_rounded, size: 18),
              label: Text(
                _locating
                    ? 'Getting location...'
                    : (_lat != null ? 'Update to current location' : 'Use my current location'),
              ),
            ),
          ),
        ]),
        if (_hoursAvailable)
          _card('Opening & delivery', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                _open ? 'Store is OPEN' : 'Store is CLOSED',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                _open ? 'Customers can order from you.' : 'New orders are paused.',
                style: const TextStyle(fontSize: 12),
              ),
              value: _open,
              onChanged: (v) => setState(() => _open = v),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(true),
                    icon: const Icon(Icons.wb_sunny_outlined, size: 16),
                    label: Text('Opens $_openT'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(false),
                    icon: const Icon(Icons.nightlight_outlined, size: 16),
                    label: Text('Closes $_closeT'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Customers can order only between these times. Set the same opening and closing time to stay open 24 hours.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            Text(
              'Delivery radius: ${_radius.round()} km',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              'How far from your store you deliver. Customers within ${_radius.round()} km of your shop can order '
              'from you; customers farther away see your store as outside the delivery range. '
              'A bigger radius brings more customers but longer, costlier rides.',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.35),
            ),
            Slider(
              value: _radius,
              min: 1,
              max: 50,
              divisions: 49,
              label: '${_radius.round()} km',
              onChanged: (v) => setState(() => _radius = v),
            ),
          ]),
        if (_msg != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _msg!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _msgOk ? AppColors.success : AppColors.error,
              ),
            ),
          ),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _saving ? null : _save,
            child: BusyButtonLabel(busy: _saving, label: 'Save store settings'),
          ),
        ),
      ],
    );
  }
}
