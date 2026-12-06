import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/order_workflow_service.dart';
import '../services/user_lookup.dart';
import '../utils/store_kind.dart';
import '../utils/value_parsing.dart';

/// Vendor orders, tailoring jobs and store stats.
///
/// Order actions (accept / reject / preparing / ready) go through the same
/// server function the mobile app uses (`vendor_update_order_status`), so the
/// customer, rider search and timestamps stay in step whichever one the
/// vendor uses.
class VendorController extends GetxController {
  final _supabase = Supabase.instance.client;

  RxList<Map<String, dynamic>> activeOrders = <Map<String, dynamic>>[].obs;
  RxList<Map<String, dynamic>> orderHistory = <Map<String, dynamic>>[].obs;
  RxList<Map<String, dynamic>> tailoringJobs = <Map<String, dynamic>>[].obs;
  RxBool isLoadingOrders = true.obs;
  Rx<dynamic> currentVendorId = Rx<dynamic>(null);

  /// What kind of store this vendor runs. Decides which sections are shown:
  /// Prescriptions only for pharmacies, the Tailoring tab only for tailors.
  RxBool isPharmacy = false.obs;
  RxBool isTailor = false.obs;

  /// Food / ice cream store: only these stores get add-ons (same as the app).
  RxBool isFoodStore = false.obs;

  RxString totalEarnings = 'PKR 0'.obs;
  RxString averageRating = '—'.obs;

  /// vendor_orders ids with an action in progress (buttons show "Please wait").
  final RxSet<String> busyOrders = <String>{}.obs;

  // Guards initial empty state before first real Supabase fetch completes.
  bool _ordersInitialized = false;

  StreamSubscription? _vendorOrdersSub;
  StreamSubscription? _ordersSub;
  StreamSubscription? _tailoringSub;
  Timer? _refreshDebounce;

  // Statuses used by the order workflow (same strings as the app).
  static const pending = 'pending';
  static const accepted = 'accepted';
  static const preparing = 'preparing';
  static const readyForPickup = 'ready_for_pickup';
  static const waitingForRider = 'waiting_for_rider';
  static const riderAssigned = 'rider_assigned';
  static const riderAtVendor = 'rider_at_vendor';
  static const pickedUp = 'picked_up';
  static const onTheWay = 'on_the_way';
  static const delivered = 'delivered';
  static const rejected = 'rejected';
  static const cancelled = 'cancelled';
  static const deliveryException = 'delivery_exception';

  /// Order is with the rider side (ready → delivered).
  static const riderStages = {
    'ready',
    readyForPickup,
    waitingForRider,
    riderAssigned,
    riderAtVendor,
    pickedUp,
    onTheWay,
    deliveryException,
  };

  /// Order ended without delivery.
  static bool isFailedStatus(String s) =>
      s == cancelled || s == rejected || s == 'prescription_rejected';

  @override
  void onInit() {
    super.onInit();
    listenToOrders();
    listenToTailoringJobs();
    loadStats();
  }

  @override
  void onClose() {
    _vendorOrdersSub?.cancel();
    _ordersSub?.cancel();
    _tailoringSub?.cancel();
    _refreshDebounce?.cancel();
    super.onClose();
  }

  void _scheduleRefresh(dynamic vendorId) {
    _refreshDebounce?.cancel();
    // Orders changed (new / delivered / cancelled): refresh the list AND the
    // earnings + rating cards, so they never disagree with "Delivered Orders".
    _refreshDebounce = Timer(const Duration(milliseconds: 500), () {
      _refreshEnrichedOrders(vendorId);
      loadStats();
    });
  }

  Future<void> loadStats() async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      totalEarnings.value = 'PKR 0';
      averageRating.value = '—';
      return;
    }

    final userRecord = await UserLookup.byEmail(user.email!, columns: 'id');
    if (userRecord == null) {
      totalEarnings.value = 'PKR 0';
      averageRating.value = '—';
      return;
    }
    final vendorId = userRecord['id'];

    // ── Earnings ──
    try {
      List rows;
      try {
        rows = await _supabase
            .from('vendor_orders')
            .select('sub_total, status, orders!vendor_orders_order_id_fkey(order_status)')
            .eq('vendor_id', vendorId) as List;
      } catch (_) {
        rows = await _supabase
            .from('vendor_orders')
            .select('sub_total, status')
            .eq('vendor_id', vendorId)
            .eq('status', 'delivered') as List;
      }

      double total = 0;
      for (final o in rows) {
        final map = Map<String, dynamic>.from(o as Map);
        if (resolveEffectiveStatus(map) != delivered) continue;
        total += asDouble(map['sub_total']);
      }
      totalEarnings.value = total > 0 ? 'PKR ${total.toStringAsFixed(0)}' : 'PKR 0';
    } catch (_) {
      totalEarnings.value = 'PKR 0';
    }

    // ── Rating ──
    // Server-side store rating (reads every customer's store review, which
    // row security hides from a direct query).
    try {
      final res = await _supabase.rpc('get_store_rating', params: {'p_vendor_id': vendorId});
      if (res is Map && ((res['count'] as num?) ?? 0) > 0) {
        final avg = (res['average'] as num?)?.toDouble() ?? 0;
        averageRating.value = '${avg.toStringAsFixed(1)} ★';
        return;
      }
    } catch (_) {
      // Function not deployed yet: fall back to the queries below.
    }

    // Customers' reviews of this store's products also rate the store.
    try {
      final products = await _supabase
          .from('products')
          .select('id')
          .eq('vendor_id', vendorId)
          .limit(100) as List;
      double weighted = 0;
      int count = 0;
      for (final p in products) {
        final s = await _supabase.rpc('get_product_review_summary', params: {'p_product_id': p['id']});
        if (s is Map) {
          final c = (s['count'] as num?)?.toInt() ?? 0;
          if (c > 0) {
            weighted += ((s['average'] as num?)?.toDouble() ?? 0) * c;
            count += c;
          }
        }
      }
      if (count > 0) {
        averageRating.value = '${(weighted / count).toStringAsFixed(1)} ★';
        return;
      }
    } catch (_) {}

    try {
      final List<dynamic> combined = [];
      final isUuid = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(user.id);
      if (isUuid) {
        try {
          final rows = await _supabase.from('reviews').select('rating').eq('reviewee_id', user.id) as List;
          combined.addAll(rows);
        } catch (_) {}
      }
      // Store reviews written by customers are keyed by the vendor's users.id.
      try {
        final rows = await _supabase
            .from('reviews')
            .select('rating')
            .eq('reviewee_id', vendorId.toString()) as List;
        combined.addAll(rows);
      } catch (_) {}
      if (combined.isEmpty) {
        try {
          final voRows = await _supabase
              .from('vendor_orders')
              .select('order_id')
              .eq('vendor_id', vendorId)
              .limit(200) as List;
          final oids = voRows.map((v) => v['order_id']).where((id) => id != null).toSet().toList();
          if (oids.isNotEmpty) {
            final rows = await _supabase.from('reviews').select('rating').inFilter('order_id', oids) as List;
            combined.addAll(rows);
          }
        } catch (_) {}
      }

      if (combined.isNotEmpty) {
        double sum = 0;
        for (final r in combined) {
          sum += (r['rating'] as num?)?.toDouble() ?? 0.0;
        }
        averageRating.value = '${(sum / combined.length).toStringAsFixed(1)} ★';
      } else {
        averageRating.value = 'No Data';
      }
    } catch (_) {
      averageRating.value = 'No Data';
    }
  }

  void listenToOrders() {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      activeOrders.value = <Map<String, dynamic>>[];
      isLoadingOrders.value = false;
      return;
    }

    UserLookup.byEmail(user.email!, columns: 'id').then((userRecord) {
      if (userRecord == null) {
        activeOrders.value = <Map<String, dynamic>>[];
        isLoadingOrders.value = false;
        return;
      }
      final vendorId = userRecord['id'];
      currentVendorId.value = vendorId;
      detectStoreKinds();
      // Streams just tell us *something changed*; the joined data is re-read.
      // `orders` is watched too: rider stages are written there.
      _vendorOrdersSub?.cancel();
      _vendorOrdersSub = _supabase
          .from('vendor_orders')
          .stream(primaryKey: ['id'])
          .eq('vendor_id', vendorId)
          .listen((_) => _scheduleRefresh(vendorId), onError: (_) {});
      _ordersSub?.cancel();
      _ordersSub = _supabase
          .from('orders')
          .stream(primaryKey: ['id'])
          .listen((_) => _scheduleRefresh(vendorId), onError: (_) {});
      _refreshEnrichedOrders(vendorId);
    });
  }

  static String _normalize(dynamic raw) {
    final s = (raw ?? '').toString().trim().toLowerCase();
    switch (s) {
      case '':
      case 'placed':
      case 'searching':
        return pending;
      case 'confirmed':
        return accepted;
      case 'ready':
        return readyForPickup;
      case 'in_transit':
        return onTheWay;
      case 'canceled':
        return cancelled;
      default:
        return s;
    }
  }

  /// The status to show for a vendor order: the store's own part
  /// (`vendor_orders.status`) combined with the whole order
  /// (`orders.order_status`, where rider stages are written).
  static String resolveEffectiveStatus(Map<String, dynamic> o) {
    final vRaw = (o['status'] ?? 'pending').toString().toLowerCase().trim();
    final master = o['orders'] is Map ? _normalize(o['orders']['order_status']) : '';

    if (vRaw == 'prescription_rejected') return 'prescription_rejected';
    if (vRaw == 'cancelled' || vRaw == 'rejected') {
      return master == rejected ? rejected : cancelled;
    }
    if (master == delivered || vRaw == 'delivered' || vRaw == 'completed') return delivered;
    if (master == cancelled || master == rejected) return master;
    if (master == 'refunded' || master == 'failed' || master == 'payment_failed') return cancelled;
    if (riderStages.contains(master)) return master;

    switch (vRaw) {
      case '':
      case 'placed':
        return pending;
      case 'pending_prescription':
        // Waits for the pharmacy's prescription review before it can be accepted.
        return 'pending_prescription';
      case 'confirmed':
        return accepted;
      case 'ready_for_pickup':
        // This store is ready; other stores in the same order are not yet.
        return 'ready';
      case 'on_the_way':
      case 'picked_up':
        return onTheWay;
      default:
        return vRaw;
    }
  }

  static bool canTransitionVendorOrder(String currentStatus, String nextStatus) {
    final cur = currentStatus.toLowerCase().trim();
    final nxt = nextStatus.toLowerCase().trim();
    if (cur == nxt) return true;
    switch (cur) {
      case 'pending':
      case 'placed':
        return nxt == accepted || nxt == cancelled || nxt == rejected;
      case 'accepted':
        return nxt == preparing || nxt == 'ready' || nxt == cancelled || nxt == rejected;
      case 'preparing':
        return nxt == 'ready' || nxt == cancelled || nxt == rejected;
      default:
        return false;
    }
  }

  Future<void> _refreshEnrichedOrders(dynamic vendorId) async {
    try {
      Future<List<dynamic>> fetch(String orderCols, String itemCols) => _supabase
          .from('vendor_orders')
          .select('*, orders!vendor_orders_order_id_fkey($orderCols, users!orders_user_id_fkey(name, phone)), '
              'order_items($itemCols)')
          .eq('vendor_id', vendorId)
          .order('created_at', ascending: false);

      const baseOrderCols =
          'id, order_status, user_id, rider_id, delivery_address, delivery_lat, delivery_lng, delivery_speed, '
          'has_prescription_items, prescription_status, customer_declaration_accepted';
      const workflowOrderCols =
          '$baseOrderCols, rejection_reason, accepted_at, ready_at, rider_assigned_at, rider_arrived_at, picked_up_at, delivered_at';
      const oldOrderCols =
          'id, order_status, user_id, delivery_address, delivery_lat, delivery_lng, delivery_speed, has_prescription_items, prescription_status';

      // Newest columns first; older databases fall back step by step.
      const attempts = <(String, String)>[
        (workflowOrderCols,
            'quantity, price_at_time, selected_addons, addons_total, selected_size, selected_color, products(name)'),
        (workflowOrderCols, 'quantity, price_at_time, selected_addons, addons_total, products(name)'),
        (baseOrderCols, 'quantity, price_at_time, selected_addons, addons_total, products(name)'),
        (oldOrderCols, 'quantity, price_at_time, selected_addons, addons_total, products(name)'),
        (oldOrderCols, 'quantity, price_at_time, products(name)'),
      ];
      List<dynamic>? data;
      Object? lastError;
      for (final (orderCols, itemCols) in attempts) {
        try {
          data = await fetch(orderCols, itemCols);
          break;
        } catch (e) {
          lastError = e;
        }
      }
      if (data == null) throw lastError ?? Exception('Orders could not be loaded');

      final rawList = List<Map<String, dynamic>>.from(data);

      // Rider name / phone for orders that already have a rider.
      final riderIds = rawList
          .map((o) => o['orders'] is Map ? o['orders']['rider_id'] : null)
          .where((id) => id != null)
          .toSet()
          .toList();
      final riders = <String, Map<String, dynamic>>{};
      if (riderIds.isNotEmpty) {
        try {
          final rows = await _supabase.from('users').select('id, name, phone').inFilter('id', riderIds) as List;
          for (final r in rows) {
            riders[r['id'].toString()] = Map<String, dynamic>.from(r as Map);
          }
        } catch (_) {}
      }

      final list = <Map<String, dynamic>>[];
      for (final item in rawList) {
        final copy = Map<String, dynamic>.from(item);
        copy['vendor_part_status'] = copy['status'];
        copy['status'] = resolveEffectiveStatus(copy);
        final rid = copy['orders'] is Map ? copy['orders']['rider_id']?.toString() : null;
        if (rid != null && riders[rid] != null) copy['rider'] = riders[rid];
        list.add(copy);
      }

      bool finished(Map<String, dynamic> o) {
        final st = o['status'].toString();
        return st == delivered || isFailedStatus(st);
      }

      final active = list.where((o) => !finished(o)).toList();
      final history = list.where(finished).toList();

      // A store that does not answer within 30 minutes loses the order, so
      // the customer is not left waiting (same rule as the app).
      final nowUtc = DateTime.now().toUtc();
      for (final o in active.toList()) {
        // Prescription orders are exempt: their clock restarts at the
        // pharmacy's review, so created_at would reject them on approval.
        if (o['status'] == pending && o['requires_prescription'] != true && o['created_at'] != null) {
          final created = DateTime.tryParse(o['created_at'].toString())?.toUtc();
          if (created != null && nowUtc.difference(created).inMinutes >= 30) {
            final masterId = (o['orders'] is Map ? o['orders']['id'] : null) ?? o['order_id'];
            if (masterId == null) continue;
            final res = await OrderWorkflowService.vendorUpdate(
              masterId,
              'reject',
              reason: 'The store did not respond within 30 minutes.',
            );
            if (res.success) {
              active.removeWhere((x) => x['id'] == o['id']);
              history.insert(0, {...o, 'status': rejected});
            }
          }
        }
      }

      // Any order carrying prescription medicines proves this is a pharmacy.
      if (list.any((o) =>
          o['requires_prescription'] == true ||
          o['status'] == 'pending_prescription' ||
          (o['orders'] is Map && o['orders']['has_prescription_items'] == true))) {
        isPharmacy.value = true;
      }

      _ordersInitialized = true;
      activeOrders.value = active;
      orderHistory.value = history;
      isLoadingOrders.value = false;
    } catch (e) {
      debugPrint('Vendor orders fetch failed: $e');
      if (!_ordersInitialized) {
        _ordersInitialized = true;
        activeOrders.value = <Map<String, dynamic>>[];
      }
      isLoadingOrders.value = false;
    }
  }

  /// Live tailoring jobs for this vendor (updates as customers book).
  void listenToTailoringJobs() {
    final user = _supabase.auth.currentUser;
    final email = user?.email;
    if (email == null) return;

    UserLookup.byEmail(email, columns: 'id').then((userRecord) {
      if (userRecord == null) return;
      _tailoringSub?.cancel();
      _tailoringSub = _supabase
          .from('tailoring_requests')
          .stream(primaryKey: ['id'])
          .eq('vendor_id', userRecord['id'])
          .listen((data) {
        if (data.isNotEmpty) isTailor.value = true;
        final open = data
            .where((o) => o['status'] != 'completed' && o['status'] != 'picked_up_from_tailor')
            .toList()
          ..sort((a, b) => (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));
        tailoringJobs.assignAll(open);
      }, onError: (e) => debugPrint('Tailoring jobs stream failed: $e'));
    });
  }

  /// Kept for older callers: the stream above already keeps jobs live.
  Future<void> loadTailoringJobs() async => listenToTailoringJobs();

  /// Re-reads the vendor's orders (used after reviewing a prescription etc.).
  Future<void> refreshOrders() async {
    final id = currentVendorId.value;
    if (id != null) await _refreshEnrichedOrders(id);
  }

  /// Figures out whether this vendor is a pharmacy and/or a tailor.
  /// Nothing in the database says so directly, so we look at several clues
  /// and every clue is optional (a missing table/column never breaks it).
  Future<void> detectStoreKinds() async {
    final id = currentVendorId.value;
    if (id == null) return;
    bool pharm = isPharmacy.value;
    bool tailor = isTailor.value;

    bool hasPharm(String t) =>
        t.contains('pharm') || t.contains('medic') || t.contains('chemist') || t.contains('drug');
    bool hasTailor(String t) => t.contains('tailor') || t.contains('stitch');

    // 1) Categories of the vendor's own products.
    try {
      final rows = await _supabase.from('products').select('category').eq('vendor_id', id) as List;
      for (final r in rows) {
        final c = (r['category'] ?? '').toString().toLowerCase();
        if (hasPharm(c)) pharm = true;
        if (hasTailor(c)) tailor = true;
      }
    } catch (_) {}

    // 2) Store type / name stored on the vendor or user row.
    try {
      final v = await _supabase.from('vendors').select().eq('user_id', id).maybeSingle();
      if (v != null) {
        for (final e in v.entries) {
          final k = e.key.toString().toLowerCase();
          final val = (e.value ?? '').toString().toLowerCase();
          final isTypeField = k == 'category' ||
              k == 'store_type' ||
              k == 'vendor_type' ||
              k == 'business_type' ||
              k == 'store_category' ||
              k == 'type' ||
              k == 'store_name';
          if (isTypeField) {
            if (hasPharm(val)) pharm = true;
            if (hasTailor(val)) tailor = true;
          }
        }
      }
    } catch (_) {}
    try {
      final u = await UserLookup.current(columns: '*');
      if (u != null) {
        for (final f in ['store_name', 'name', 'category', 'store_type', 'vendor_type']) {
          final val = (u[f] ?? '').toString().toLowerCase();
          if (hasPharm(val)) pharm = true;
          if (hasTailor(val)) tailor = true;
        }
      }
    } catch (_) {}

    // 3) Real activity: this vendor already received prescriptions / tailoring
    //    jobs, or has a tailoring shop profile.
    if (!pharm) {
      try {
        final r = await _supabase.from('prescriptions').select('id').eq('vendor_id', id).limit(1) as List;
        if (r.isNotEmpty) pharm = true;
      } catch (_) {}
    }
    if (!tailor) {
      try {
        final r = await _supabase.from('tailoring_requests').select('id').eq('vendor_id', id).limit(1) as List;
        if (r.isNotEmpty) tailor = true;
      } catch (_) {}
    }
    if (!tailor) {
      try {
        final r = await _supabase
            .from('tailoring_vendor_profiles')
            .select('vendor_id')
            .eq('vendor_id', id)
            .limit(1) as List;
        if (r.isNotEmpty) tailor = true;
      } catch (_) {}
    }

    isPharmacy.value = pharm;
    isTailor.value = tailor;
    isFoodStore.value = await StoreKind.isFoodVendor(id);
  }

  // ── Order actions (server workflow) ────────────────────────────────────

  dynamic _masterOrderId(Map<String, dynamic> vendorOrder) =>
      (vendorOrder['orders'] is Map ? vendorOrder['orders']['id'] : null) ?? vendorOrder['order_id'];

  Future<WorkflowResult> _runAction(
    Map<String, dynamic> vendorOrder,
    String action, {
    String? reason,
    double? lat,
    double? lng,
  }) async {
    final masterId = _masterOrderId(vendorOrder);
    if (masterId == null) return const WorkflowResult(false, 'Order id is missing.');
    final key = vendorOrder['id'].toString();
    busyOrders.add(key);
    try {
      final res = await OrderWorkflowService.vendorUpdate(masterId, action, reason: reason, lat: lat, lng: lng);
      await refreshOrders();
      return res;
    } finally {
      busyOrders.remove(key);
    }
  }

  Future<WorkflowResult> acceptOrder(Map<String, dynamic> vendorOrder) => _runAction(vendorOrder, 'accept');

  Future<WorkflowResult> rejectOrder(Map<String, dynamic> vendorOrder, String reason) =>
      _runAction(vendorOrder, 'reject', reason: reason);

  Future<WorkflowResult> markPreparing(Map<String, dynamic> vendorOrder) => _runAction(vendorOrder, 'preparing');

  /// Order is packed. The server starts the rider search from the store.
  /// The browser location is sent only as a hint; the store location saved
  /// in Store Settings is used when it is not available.
  Future<WorkflowResult> markReady(Map<String, dynamic> vendorOrder) async {
    double? lat;
    double? lng;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm != LocationPermission.denied && perm != LocationPermission.deniedForever) {
        final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high)
            .timeout(const Duration(seconds: 10));
        if (!pos.isMocked) {
          lat = pos.latitude;
          lng = pos.longitude;
        }
      }
    } catch (_) {}
    return _runAction(vendorOrder, 'ready', lat: lat, lng: lng);
  }

  /// Older entry point (status name instead of action). Kept so any caller
  /// still goes through the server workflow.
  Future<void> updateOrderStatus(dynamic orderId, String newStatus) async {
    Map<String, dynamic>? match;
    for (final o in activeOrders) {
      if (o['id'] == orderId) {
        match = o;
        break;
      }
    }
    if (match == null) {
      Get.snackbar('Order not found', 'Refresh and try again.', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    WorkflowResult res;
    switch (newStatus.toLowerCase().trim()) {
      case 'accepted':
        res = await acceptOrder(match);
        break;
      case 'cancelled':
      case 'rejected':
        res = await rejectOrder(match, 'The store is unable to fulfil this order right now.');
        break;
      case 'preparing':
        res = await markPreparing(match);
        break;
      case 'ready':
      case 'ready_for_pickup':
      case 'on_the_way':
        res = await markReady(match);
        break;
      default:
        res = const WorkflowResult(false, 'Delivery is completed by the rider after verifying the customer OTP.');
    }
    Get.snackbar(res.success ? 'Updated' : 'Not updated', res.message, snackPosition: SnackPosition.BOTTOM);
  }

  Future<void> updateTailoringStatus(dynamic requestId, String newStatus) async {
    try {
      await _supabase.from('tailoring_requests').update({'status': newStatus}).eq('id', requestId);
      final i = tailoringJobs.indexWhere((job) => job['id']?.toString() == requestId.toString());
      if (i != -1) {
        if (newStatus == 'completed' || newStatus == 'picked_up_from_tailor' || newStatus == 'rejected') {
          tailoringJobs.removeAt(i);
        } else {
          tailoringJobs[i] = {...tailoringJobs[i], 'status': newStatus};
        }
      }
      Get.snackbar('Success', 'Tailoring job marked as ${newStatus.replaceAll('_', ' ')}',
          snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      Get.snackbar('Error', 'Failed to update tailoring job: $e');
    }
  }
}
