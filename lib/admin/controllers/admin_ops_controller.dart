import 'dart:async';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/user_model.dart';
import '../../services/financial_service.dart';
import '../models/admin_models.dart';
import '../repository/admin_repository.dart';

/// Returns true only for real vendor-uploaded products (excluding seeded/mock
/// rows that use external placeholder URLs like source.unsplash.com).
bool isVendorUploadedProduct(Map<String, dynamic> p) {
  if (p['is_deleted'] == true) return false;
  var url = (p['image_url']?.toString().trim() ?? '')
      .replaceAll(RegExp(r'''[\[\]"']'''), '');
  if (url.contains(',')) url = url.split(',').first.trim();
  final lower = url.toLowerCase();
  if (!lower.startsWith('http')) return false;
  if (lower.contains('source.unsplash.com') ||
      lower.contains('unsplash.com') ||
      lower.contains('picsum.photos') ||
      lower.contains('placeholder')) {
    return false;
  }
  return lower.contains('supabase.co/storage/') || lower.contains('product-images');
}

/// Phase 1 admin operations: customers, orders, disputes, account status.
class AdminOpsController extends GetxController {
  final AdminRepository repo = AdminRepository();

  final allUsers = <UserModel>[].obs;
  final orders = <AdminOrder>[].obs;
  final disputes = <AdminDispute>[].obs;
  final products = <Map<String, dynamic>>[].obs;
  /// vendor store rows keyed by users.id (vendors.user_id)
  final stores = <String, Map<String, dynamic>>{}.obs;
  final loading = true.obs;

  // Filter chips shared between the dashboard overview cards and the tabs.
  final ordersFilter = 'live'.obs;      // live | all | delivered | cancelled | voided
  final disputesFilter = 'open'.obs;    // open | resolved | all
  final error = RxnString();

  final feeConfig = const FeeConfig().obs;
  final savingFees = false.obs;
  final syncingCommissions = false.obs;
  final vendorOrders = <Map<String, dynamic>>[].obs;

  final _subs = <StreamSubscription>[];

  List<UserModel> get customers =>
      allUsers.where((u) => u.role == 'customer').toList();
  List<UserModel> get activeRiders => allUsers
      .where((u) => u.role == 'rider' &&
          u.verificationStatus == 'approved' && u.accountStatus == 'active')
      .toList();

  double get totalCompanyCommission => orders
      .where((o) => o.isDeliveredEligible)
      .fold<double>(0, (s, o) => s + o.resolvedCommission(feeConfig.value).companyCommission);

  double get totalRiderNetEarnings => orders
      .where((o) => o.isDeliveredEligible)
      .fold<double>(0, (s, o) => s + o.resolvedCommission(feeConfig.value).riderEarning);

  double get totalDeliveryVolume => orders
      .where((o) => o.isDeliveredEligible)
      .fold<double>(0, (s, o) => s + o.fare);

  double get totalSubmissionFees => orders
      .where((o) => !o.isVoidOrInactive)
      .fold<double>(0, (s, o) => s + o.submissionFee);

  int get voidOrRefundedCount => orders.where((o) => o.isRefunded || o.isFailedPayment).length;

  UserModel? userById(String? id) {
    if (id == null) return null;
    for (final u in allUsers) {
      if (u.id == id) return u;
    }
    return null;
  }

  AdminOrder? orderById(String id) {
    for (final o in orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  @override
  void onInit() {
    super.onInit();
    _listen(repo.usersStream(),
        (rows) => allUsers.value = rows.map((e) => UserModel.fromJson(e)).toList());
    _listen(repo.ordersStream(), (rows) {
      final l = rows.map((e) => AdminOrder.fromJson(e)).toList();
      l.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
      orders.value = l;
    });
    _listen(repo.disputesStream(), (rows) {
      final l = rows.map((e) => AdminDispute.fromJson(e)).toList();
      l.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
      disputes.value = l;
    });
    // Only real products uploaded by vendors to Supabase Storage (hide mock/seed rows).
    _listen(repo.productsStream(),
        (rows) => products.value = rows.where(isVendorUploadedProduct).toList());
    _listen(repo.vendorsStream(), (rows) {
      final m = <String, Map<String, dynamic>>{};
      for (final v in rows) {
        final uid = v['user_id']?.toString();
        if (uid != null && uid.isNotEmpty) m[uid] = v;
      }
      stores.value = m;
    });
    loadFinancialState();
    Future.delayed(const Duration(seconds: 3), () => loading.value = false);
  }

  Future<void> loadFinancialState() async {
    feeConfig.value = await FinancialService.loadFeeConfig();
    try {
      final rows = await repo.fetch('vendor_orders');
      vendorOrders.value = rows;
    } catch (_) {}
  }

  Future<String?> updateFeeConfig(FeeConfig next) async {
    savingFees.value = true;
    try {
      final err = await FinancialService.saveFeeConfig(next);
      if (err == null) {
        feeConfig.value = next;
      }
      return err;
    } finally {
      savingFees.value = false;
    }
  }

  Future<String> syncPendingCommissions() async {
    syncingCommissions.value = true;
    try {
      final msg = await FinancialService.syncPendingCommissions();
      await reload();
      return msg;
    } finally {
      syncingCommissions.value = false;
    }
  }

  void _listen(Stream<List<Map<String, dynamic>>> s,
      void Function(List<Map<String, dynamic>>) onData) {
    _subs.add(s.listen((rows) {
      try {
        onData(rows);
        error.value = null;
      } catch (e) {
        error.value = 'Could not read data: $e';
      }
      loading.value = false;
    }, onError: (e) {
      error.value = 'Could not load data: $e';
      loading.value = false;
    }));
  }

  /// One-shot reload (used after an action, in case realtime is off).
  Future<void> reload() async {
    try {
      allUsers.value = (await repo.fetch('users')).map((e) => UserModel.fromJson(e)).toList();
      orders.value = (await repo.fetch('orders')).map((e) => AdminOrder.fromJson(e)).toList();
      disputes.value = (await repo.fetch('disputes')).map((e) => AdminDispute.fromJson(e)).toList();
      await loadFinancialState();
    } catch (_) {}
  }

  /// Runs an action; returns null on success or the real error message.
  Future<String?> _run(Future<void> Function() f) async {
    try {
      await f();
      await reload();
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> setUserStatus(String userId, String status, String reason) =>
      _run(() => repo.setUserStatus(userId, status, reason));
  Future<String?> cancelOrder(String orderId, String reason) async {
    final err = await _run(() => repo.cancelOrder(orderId, reason));
    if (err == null) {
      await FinancialService.syncOrderFinancials(
        orderId: int.tryParse(orderId) ?? orderId,
        deliveryFee: 0,
        orderStatus: 'cancelled',
      );
      await reload();
    }
    return err;
  }
  Future<String?> reassignOrder(String orderId, String riderId, String reason) =>
      _run(() => repo.reassignOrder(orderId, riderId, reason));
  Future<String?> resolveDeliveryException(String orderId, String decision, String notes) =>
      _run(() => repo.resolveDeliveryException(orderId, decision, notes));
  Future<String?> resolveDispute(String id, String resolution, String reason) =>
      _run(() => repo.resolveDispute(id, resolution, reason));

  @override
  void onClose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.onClose();
  }
}