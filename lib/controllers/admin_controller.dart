import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';
import '../models/order_model.dart';

class AdminController extends GetxController {
  final _supabase = Supabase.instance.client;

  var riders = <UserModel>[].obs;
  var vendors = <UserModel>[].obs;
  var orders = <OrderModel>[].obs;
  var disputes = <Map<String, dynamic>>[].obs;

  var isLoading = true.obs;

  /// Last error from reviewUser (shown inside the review sheet, because a
  /// snackbar can be hidden behind the bottom sheet).
  final lastError = RxnString();

  @override
  void onInit() {
    super.onInit();
    _listenToUsers();
    _listenToOrders();
    _listenToDisputes();
  }

  void _listenToUsers() {
    _supabase.from('users').stream(primaryKey: ['id']).listen((data) {
      final List<UserModel> allUsers = data.map((e) => UserModel.fromJson(e)).toList();

      riders.value = allUsers.where((u) => u.role == 'rider').toList();
      vendors.value = allUsers.where((u) => u.role == 'vendor').toList();

      isLoading.value = false;
    }, onError: (error) {
      debugPrint('Error listening to users: $error');
      isLoading.value = false;
    });
  }

  void _listenToOrders() {
    _supabase.from('orders').stream(primaryKey: ['id']).listen((data) {
      orders.value = data.map((e) => OrderModel.fromJson(e)).toList();
    }, onError: (error) {
      debugPrint('Error listening to orders: $error');
    });
  }

  void _listenToDisputes() {
    _supabase.from('disputes').stream(primaryKey: ['id']).listen((data) {
      disputes.value = List<Map<String, dynamic>>.from(data);
    }, onError: (error) {
      // Real data only: never show fake disputes.
      debugPrint('Error listening to disputes: $error');
      disputes.value = [];
    });
  }

  void _patchLocalUser(RxList<UserModel> list, String id, String newStatus) {
    final i = list.indexWhere((u) => u.id == id);
    if (i == -1) return;
    final o = list[i];
    list[i] = o.copyWith(verificationStatus: newStatus);
    list.refresh();
  }

  /// Admin decision on a rider/vendor application.
  /// A rider can only be approved once BOTH CNIC images are on file.
  Future<bool> reviewUser(UserModel u, {required bool approve, String? reason}) async {
    if (approve && u.role == 'rider' && !u.hasCnicImages) {
      Get.snackbar('Cannot approve', 'Rider has not uploaded both CNIC images.');
      return false;
    }
    if (!approve && (reason ?? '').trim().isEmpty) {
      Get.snackbar('Reason required', 'Please enter a rejection reason.');
      return false;
    }
    lastError.value = null;
    final decided = approve ? 'approved' : 'rejected';

    // 1) Preferred: server-side check (admin identity, CNIC on file, audit) via RPC.
    try {
      final res = await _supabase.rpc('admin_review_user', params: {
        'p_user_id': int.parse(u.id),
        'p_approved': approve,
        'p_reason': approve ? '' : reason!.trim(),
      });
      if (res is Map) {
        if (res['success'] == true) {
          _patchLocalUser(riders, u.id, decided);
          _patchLocalUser(vendors, u.id, decided);
          Get.snackbar('Success', approve ? 'Account approved' : 'Application rejected');
          return true;
        }
        lastError.value = (res['message'] ?? 'The review was not applied.').toString();
        Get.snackbar('Cannot complete', lastError.value!);
        return false;
      }
    } on PostgrestException catch (e) {
      final missing = e.code == 'PGRST202' ||
          e.code == '42883' ||
          e.message.contains('Could not find the function');
      if (!missing) {
        lastError.value = e.message;
        Get.snackbar('Error', e.message);
        return false;
      }
      debugPrint('admin_review_user not installed, using legacy update: ${e.message}');
    } catch (e) {
      debugPrint('admin_review_user error: $e');
    }

    // 2) Legacy fallback (only when portal_admin_setup.sql has not been run yet).
    try {
      final s = decided;
      List rows;
      try {
        rows = await _supabase.from('users').update({
          'verification_status': s,
          'rejection_reason': approve ? null : reason!.trim(),
          'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', u.id).select('id');
      } on PostgrestException catch (e) {
        // Columns rejection_reason / reviewed_at may not exist yet:
        // still save the decision itself.
        debugPrint('reviewUser full update failed: ${e.message}');
        rows = await _supabase
            .from('users')
            .update({'verification_status': s})
            .eq('id', u.id)
            .select('id');
      }
      if (rows.isEmpty) {
        // No error but nothing changed = blocked by RLS (admin has no UPDATE policy).
        lastError.value =
            'Database blocked the update (RLS). Run fix_admin_review.sql in Supabase.';
        Get.snackbar('Error', lastError.value!);
        return false;
      }
      _patchLocalUser(riders, u.id, s);
      _patchLocalUser(vendors, u.id, s);
      Get.snackbar('Success', approve ? 'Account approved' : 'Application rejected');
      return true;
    } catch (e) {
      debugPrint('reviewUser error: $e');
      lastError.value = e is PostgrestException ? e.message : e.toString();
      Get.snackbar('Error', 'Failed to update status');
      return false;
    }
  }

  Future<void> updateStatus(String table, String id, String newStatus) async {
    try {
      if (table == 'users') {
        await _supabase.from(table).update({'verification_status': newStatus}).eq('id', id);
        // Update on-screen lists right away (don't wait for realtime stream)
        _patchLocalUser(riders, id, newStatus);
        _patchLocalUser(vendors, id, newStatus);
      } else {
        await _supabase.from(table).update({'status': newStatus}).eq('id', id);
      }
      Get.snackbar('Success', 'Status updated to $newStatus');
    } catch (e) {
      Get.snackbar('Error', 'Failed to update status');
    }
  }
}