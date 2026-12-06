import 'dart:async';
import 'package:get/get.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PickedErrandLocation {
  final String address;
  final double lat;
  final double lng;

  const PickedErrandLocation({
    required this.address,
    required this.lat,
    required this.lng,
  });
}

class LocationSearchResult {
  final String name;
  final String address;
  final double lat;
  final double lng;
  const LocationSearchResult(this.name, this.address, this.lat, this.lng);

  static LocationSearchResult? fromNominatim(Map<String, dynamic> r) {
    final lat = double.tryParse('${r['lat']}');
    final lng = double.tryParse('${r['lon']}');
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) return null;
    final display = (r['display_name'] ?? '').toString().trim();
    if (display.isEmpty) return null;
    final name = (r['name'] ?? '').toString().trim();
    return LocationSearchResult(name.isNotEmpty ? name : display.split(',').first.trim(), display, lat, lng);
  }
}

class ErrandLocationPickerSheet extends StatefulWidget {
  final String title;
  final PickedErrandLocation? initial;
  final Color accentColor;

  const ErrandLocationPickerSheet({
    super.key,
    required this.title,
    this.initial,
    this.accentColor = const Color(0xFF1B5E20),
  });

  static Future<PickedErrandLocation?> pick(
    BuildContext context, {
    required String title,
    PickedErrandLocation? initial,
    Color accentColor = const Color(0xFF1B5E20),
  }) {
    return showModalBottomSheet<PickedErrandLocation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ErrandLocationPickerSheet(
        title: title,
        initial: initial,
        accentColor: accentColor,
      ),
    );
  }

  @override
  State<ErrandLocationPickerSheet> createState() => _ErrandLocationPickerSheetState();
}

class _ErrandLocationPickerSheetState extends State<ErrandLocationPickerSheet>
    with TickerProviderStateMixin {
  static const _ua = {'User-Agent': 'TezRiderApp/1.0'};
  static const _zoom = 16.0;

  final MapController _mapCtrl = MapController();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final _supabase = Supabase.instance.client;

  late LatLng _pin;
  bool _pinChosen = false;
  bool _mapReady = false;

  Timer? _searchDebounce;
  int _searchSeq = 0;
  bool _searching = false;
  String? _searchError;
  List<LocationSearchResult> _results = [];

  Timer? _reverseDebounce;
  int _reverseSeq = 0;
  bool _reverseLoading = false;
  Completer<void>? _pendingReverse;
  final Map<String, String> _reverseCache = {};

  AnimationController? _anim;
  bool _animating = false;

  bool _locating = false;
  List<Map<String, dynamic>> _savedAddresses = [];

  @override
  void initState() {
    super.initState();
    _pin = widget.initial != null
        ? LatLng(widget.initial!.lat, widget.initial!.lng)
        : const LatLng(33.6844, 73.0479);
    _pinChosen = widget.initial != null;
    if (widget.initial != null) {
      if (widget.initial!.address.trim().isNotEmpty) {
        _addressCtrl.text = widget.initial!.address;
        _reverseCache[_key(_pin)] = widget.initial!.address;
      } else {
        _scheduleReverse(immediate: true);
      }
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _useCurrentLocation(silent: true));
    }
    _loadSavedAddresses();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _reverseDebounce?.cancel();
    _anim?.dispose();
    _searchCtrl.dispose();
    _addressCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String _key(LatLng p) => '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}';

  String _coordsText(LatLng p) => '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _animateTo(LatLng target, {double? zoom}) async {
    if (!_mapReady) {
      setState(() => _pin = target);
      return;
    }
    _anim?.stop();
    _anim?.dispose();
    final start = _mapCtrl.camera.center;
    final startZoom = _mapCtrl.camera.zoom;
    final endZoom = zoom ?? (startZoom < 14 ? _zoom : startZoom);
    final ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
    _anim = ctrl;
    final curve = CurvedAnimation(parent: ctrl, curve: Curves.easeInOutCubic);
    ctrl.addListener(() {
      final t = curve.value;
      _mapCtrl.move(
        LatLng(
          start.latitude + (target.latitude - start.latitude) * t,
          start.longitude + (target.longitude - start.longitude) * t,
        ),
        startZoom + (endZoom - startZoom) * t,
      );
    });
    _animating = true;
    try {
      await ctrl.forward().orCancel.catchError((_) {}, test: (e) => e is TickerCanceled);
    } finally {
      if (identical(_anim, ctrl)) _animating = false;
    }
    if (!mounted || !identical(_anim, ctrl)) return;
    _mapCtrl.move(target, endZoom);
    setState(() => _pin = target);
  }

  void _onPositionChanged(MapPosition position, bool hasGesture) {
    final c = position.center;
    if (c == null) return;
    _pin = c;
    if (hasGesture) {
      _anim?.stop();
      _animating = false;
      _pinChosen = true;
      _searchSeq++;
      _scheduleReverse();
      if (mounted) setState(() {});
    }
  }

  void _onMapTap(TapPosition _, LatLng point) {
    FocusScope.of(context).unfocus();
    _pinChosen = true;
    _searchSeq++;
    _animateTo(point).then((_) => _scheduleReverse(immediate: true));
  }

  void _scheduleReverse({bool immediate = false}) {
    _reverseDebounce?.cancel();
    final seq = ++_reverseSeq;
    setState(() => _reverseLoading = true);
    _pendingReverse ??= Completer<void>();
    _reverseDebounce = Timer(immediate ? Duration.zero : const Duration(milliseconds: 700), () => _reverse(seq));
  }

  Future<void> _reverse(int seq) async {
    final pin = _pin;
    final key = _key(pin);
    String? address = _reverseCache[key];
    if (address == null) {
      try {
        final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
          'lat': pin.latitude.toString(),
          'lon': pin.longitude.toString(),
          'format': 'jsonv2',
          'zoom': '18',
        });
        final res = await http.get(uri, headers: _ua).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final body = json.decode(res.body) as Map<String, dynamic>;
          final d = (body['display_name'] ?? '').toString().trim();
          if (d.isNotEmpty) {
            address = d;
            _reverseCache[key] = d;
          }
        }
      } catch (_) {}
    }
    if (!mounted || seq != _reverseSeq) return;
    setState(() {
      _addressCtrl.text = address ?? 'Pinned location (${_coordsText(pin)})';
      _reverseLoading = false;
    });
    if (address == null) _toast('Could not look up the address. You can type it in the address box.');
    _pendingReverse?.complete();
    _pendingReverse = null;
  }

  void _onSearchChanged(String text) {
    _searchDebounce?.cancel();
    if (text.trim().length < 3) {
      _searchSeq++;
      setState(() {
        _results = [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 450), () => _search(text));
  }

  Future<void> _search(String query) async {
    final q = query.trim();
    if (q.length < 3) return;
    final seq = ++_searchSeq;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final c = _pin;
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': q,
        'format': 'jsonv2',
        'limit': '8',
        'addressdetails': '0',
        'viewbox': '${c.longitude - 0.5},${c.latitude + 0.5},${c.longitude + 0.5},${c.latitude - 0.5}',
        'bounded': '0',
      });
      final res = await http.get(uri, headers: _ua).timeout(const Duration(seconds: 8));
      if (!mounted || seq != _searchSeq) return;
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final list = (json.decode(res.body) as List)
          .map((e) => LocationSearchResult.fromNominatim(Map<String, dynamic>.from(e as Map)))
          .whereType<LocationSearchResult>()
          .toList();
      setState(() {
        _results = list;
        _searchError = list.isEmpty ? 'No places found for "$q". Try a nearby landmark or area name.' : null;
      });
    } catch (_) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _results = [];
        _searchError = 'Search is unavailable. Check your connection and try again.';
      });
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _searching = false);
    }
  }

  Future<void> _selectResult(LocationSearchResult r) async {
    _searchSeq++;
    _reverseDebounce?.cancel();
    _reverseSeq++;
    final target = LatLng(r.lat, r.lng);
    _reverseCache[_key(target)] = r.address;
    FocusScope.of(context).unfocus();
    setState(() {
      _pinChosen = true;
      _results = [];
      _searchError = null;
      _searchCtrl.text = r.name;
      _addressCtrl.text = r.address;
      _reverseLoading = false;
    });
    _pendingReverse?.complete();
    _pendingReverse = null;
    await _animateTo(target, zoom: _zoom);
  }

  Future<void> _useCurrentLocation({bool silent = false}) async {
    setState(() => _locating = true);
    final seqAtStart = _searchSeq;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (!silent) _toast('Turn on location services to use your current location.');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (!silent) _toast('Location permission is off. Search for a place or move the map instead.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high)
          .timeout(const Duration(seconds: 15));
      if (!mounted || (silent && (_pinChosen || seqAtStart != _searchSeq))) return;
      _searchSeq++;
      setState(() => _pinChosen = true);
      await _animateTo(LatLng(pos.latitude, pos.longitude), zoom: _zoom);
      if (mounted) _scheduleReverse(immediate: true);
    } catch (_) {
      if (!silent) _toast('Could not get your current location. Try again or search instead.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _loadSavedAddresses() async {
    try {
      final email = _supabase.auth.currentUser?.email;
      if (email == null) return;
      final u = await _supabase.from('users').select('id').ilike('email', email).maybeSingle();
      if (u == null) return;
      final rows = await _supabase
          .from('addresses')
          .select('label, address')
          .eq('user_id', u['id'])
          .order('created_at', ascending: false)
          .limit(6) as List;
      if (mounted) setState(() => _savedAddresses = rows.cast<Map<String, dynamic>>());
    } catch (_) {}
  }

  Future<void> _confirm() async {
    if (!_pinChosen) {
      _toast('Search for a place, move the map, or use your location first.');
      return;
    }
    final point = _mapReady ? _mapCtrl.camera.center : _pin;
    if (_reverseLoading && _pendingReverse != null) {
      try {
        await _pendingReverse!.future.timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
    if (!mounted) return;
    final addr = _addressCtrl.text.trim();
    Navigator.pop(
      context,
      PickedErrandLocation(
        address: addr.isEmpty ? 'Pinned location (${_coordsText(point)})' : addr,
        lat: point.latitude,
        lng: point.longitude,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final accent = widget.accentColor;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        height: h * 0.9,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(children: [
                Icon(Icons.location_on_rounded, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(widget.title,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1A1340))),
                ),
                IconButton(
                  tooltip: 'Close'.tr,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ]),
            ),
            _searchBar(accent),
            if (_results.isNotEmpty || _searchError != null) _resultsPanel(accent),
            if (_results.isEmpty && _savedAddresses.isNotEmpty) _savedChips(accent),
            const SizedBox(height: 10),
            Expanded(child: _map(accent)),
            _bottomPanel(accent),
          ],
        ),
      ),
    );
  }

  Widget _searchBar(Color accent) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          controller: _searchCtrl,
          focusNode: _searchFocus,
          textInputAction: TextInputAction.search,
          onChanged: _onSearchChanged,
          onSubmitted: (v) {
            _searchDebounce?.cancel();
            _search(v);
          },
          decoration: InputDecoration(
            hintText: 'Search area, street, market, shop or landmark'.tr,
            hintStyle: const TextStyle(fontSize: 13),
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : (_searchCtrl.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search'.tr,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null),
            filled: true,
            fillColor: const Color(0xFFF3F4F6),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
      );

  Widget _resultsPanel(Color accent) => Container(
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        constraints: const BoxConstraints(maxHeight: 220),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
        ),
        child: _searchError != null
            ? Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.info_outline_rounded, size: 18, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_searchError!, style: const TextStyle(fontSize: 12.5))),
                ]),
              )
            : ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: _results.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final r = _results[i];
                  return ListTile(
                    dense: true,
                    minVerticalPadding: 10,
                    leading: Icon(Icons.place_rounded, color: accent, size: 20),
                    title: Text(r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text(r.address, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5)),
                    onTap: () => _selectResult(r),
                  );
                },
              ),
      );

  Widget _savedChips(Color accent) => SizedBox(
        height: 48,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          itemCount: _savedAddresses.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final s = _savedAddresses[i];
            final addr = (s['address'] ?? '').toString();
            return ActionChip(
              avatar: Icon(Icons.bookmark_rounded, size: 14, color: accent),
              label: Text((s['label'] ?? 'Saved').toString(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              onPressed: addr.isEmpty
                  ? null
                  : () {
                      _searchCtrl.text = addr;
                      _searchDebounce?.cancel();
                      _search(addr);
                    },
            );
          },
        ),
      );

  Widget _map(Color accent) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapCtrl,
                options: MapOptions(
                  initialCenter: _pin,
                  initialZoom: _pinChosen ? _zoom : 13,
                  onMapReady: () => _mapReady = true,
                  onPositionChanged: _onPositionChanged,
                  onTap: _onMapTap,
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.tezrider.app',
                  ),
                ],
              ),
              IgnorePointer(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 40),
                    child: Icon(Icons.location_pin, size: 46, color: _pinChosen ? accent : Colors.grey),
                  ),
                ),
              ),
              PositionedDirectional(
                start: 10,
                end: 64,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _pinChosen ? 'Drag the map to fine-tune the pin' : 'Search, tap or drag the map to set the location',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF374151)),
                  ),
                ),
              ),
              PositionedDirectional(
                end: 10,
                top: 10,
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  elevation: 3,
                  child: IconButton(
                    tooltip: 'Use my current location'.tr,
                    onPressed: _locating ? null : () => _useCurrentLocation(),
                    icon: _locating
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(Icons.my_location_rounded, color: accent),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _bottomPanel(Color accent) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _addressCtrl,
              maxLines: 2,
              minLines: 1,
              decoration: InputDecoration(
                labelText: _reverseLoading ? 'Finding address…' : 'Selected address (you can edit it)',
                hintText: 'House, street, market or shop name'.tr,
                prefixIcon: _reverseLoading
                    ? const Padding(
                        padding: EdgeInsets.all(13),
                        child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : const Icon(Icons.edit_location_alt_outlined, size: 20),
                filled: true,
                fillColor: const Color(0xFFF8F9FA),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
            ),
            if (_pinChosen)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 6, start: 4),
                child: Text('📍 ${_coordsText(_pin)}',
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280))),
              ),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _animating ? null : _confirm,
                icon: const Icon(Icons.check_circle_rounded),
                label: Text(_reverseLoading ? 'Confirm Location (finding address…)' : 'Confirm Location',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _pinChosen ? accent : Colors.grey.shade400,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      );
}
