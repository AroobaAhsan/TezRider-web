import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/prescription_model.dart';

class PrescriptionService {
  final _supabase = Supabase.instance.client;

  static const bucket = 'prescriptions';

  /// A viewable URL for a stored prescription. New rows (mobile app) hold a
  /// path in the private `prescriptions` bucket; older rows hold a full URL.
  Future<String?> viewUrl(String stored) async {
    final s = stored.trim();
    if (s.isEmpty) return null;
    if (s.startsWith('http')) return s;
    try {
      return await _supabase.storage.from(bucket).createSignedUrl(s, 60 * 10);
    } catch (e) {
      debugPrint('Prescription signed URL failed: $e');
      return null;
    }
  }

  /// Server-side review (same as the app): checks the caller is the vendor
  /// and updates the prescription, store order, order and customer
  /// notification together. Returns null when the function is not deployed,
  /// so the caller can fall back to the older direct updates.
  Future<bool?> _reviewOnServer(String prescriptionId, {required bool approve, String? notes}) async {
    try {
      await _supabase.rpc('review_prescription', params: {
        'p_prescription_id': int.tryParse(prescriptionId) ?? prescriptionId,
        'p_approve': approve,
        'p_notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
      });
      return true;
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.code == '42883') return null;
      debugPrint('review_prescription failed: ${e.code} ${e.message}');
      return false;
    } catch (e) {
      debugPrint('review_prescription failed: $e');
      return false;
    }
  }

  /// Upload Prescription
  Future<PrescriptionModel?> uploadPrescription({
    required String vendorOrderId,
    required String customerId,
    required String prescriptionImageUrl,
    String? orderId,
    String? vendorId,
    String? productId,
    bool customerDeclarationAccepted = false,
  }) async {
    try {
      dynamic resolvedVendorId;
      if (vendorId != null && vendorId.isNotEmpty) {
        resolvedVendorId = int.tryParse(vendorId) ?? vendorId;
      } else if (vendorOrderId.isNotEmpty && int.tryParse(vendorOrderId) != null) {
        try {
          final vendorOrder = await _supabase
              .from('vendor_orders')
              .select('vendor_id')
              .eq('id', int.parse(vendorOrderId))
              .maybeSingle();
          resolvedVendorId = vendorOrder?['vendor_id'];
        } catch (_) {}
      }

      final dynamic custId = int.tryParse(customerId) ?? customerId;
      final dynamic voId = vendorOrderId.isNotEmpty ? (int.tryParse(vendorOrderId) ?? vendorOrderId) : null;
      final dynamic ordId = (orderId != null && orderId.isNotEmpty) ? (int.tryParse(orderId) ?? orderId) : null;
      final dynamic prodId = (productId != null && productId.isNotEmpty) ? (int.tryParse(productId) ?? productId) : null;

      final dataToInsert = <String, dynamic>{
        'prescription_image_url': prescriptionImageUrl,
        'status': 'pending',
        'uploaded_at': DateTime.now().toUtc().toIso8601String(),
        'customer_declaration_accepted': customerDeclarationAccepted,
      };

      if (voId != null) dataToInsert['vendor_order_id'] = voId;
      if (ordId != null) dataToInsert['order_id'] = ordId;
      if (custId != null) dataToInsert['customer_id'] = custId;
      if (resolvedVendorId != null) dataToInsert['vendor_id'] = resolvedVendorId;
      if (prodId != null) dataToInsert['product_id'] = prodId;

      final response = await _supabase
          .from('prescriptions')
          .insert(dataToInsert)
          .select()
          .single();

      return PrescriptionModel.fromJson(response);
    } catch (e) {
      debugPrint('uploadPrescription Error: $e');
      return null;
    }
  }

  /// Record Customer Declaration for Non-Prescription (OTC) Medicines
  Future<bool> recordCustomerDeclaration({
    required String orderId,
    required String customerId,
    String? vendorId,
    String? productId,
  }) async {
    try {
      final nowUtc = DateTime.now().toUtc().toIso8601String();
      final dynamic custId = int.tryParse(customerId) ?? customerId;
      final dynamic ordId = int.tryParse(orderId) ?? orderId;
      final dynamic vId = (vendorId != null && vendorId.isNotEmpty) ? (int.tryParse(vendorId) ?? vendorId) : null;
      final dynamic pId = (productId != null && productId.isNotEmpty) ? (int.tryParse(productId) ?? productId) : null;

      final dataToInsert = <String, dynamic>{
        'order_id': ordId,
        'customer_id': custId,
        'prescription_image_url': '',
        'status': 'not_required',
        'customer_declaration_accepted': true,
        'declaration_timestamp': nowUtc,
        'uploaded_at': nowUtc,
      };
      if (vId != null) dataToInsert['vendor_id'] = vId;
      if (pId != null) dataToInsert['product_id'] = pId;

      await _supabase.from('prescriptions').insert(dataToInsert);
      return true;
    } catch (e) {
      debugPrint('recordCustomerDeclaration Error: $e');
      return false;
    }
  }

  /// Fetch prescriptions uploaded by a customer
  Future<List<PrescriptionModel>> getPrescriptionsByCustomer(
      String customerId) async {
    try {
      final response = await _supabase
          .from('prescriptions')
          .select()
          .eq('customer_id', int.parse(customerId))
          .order('uploaded_at', ascending: false);

      return response
          .map<PrescriptionModel>(
            (item) => PrescriptionModel.fromJson(item),
          )
          .toList();
    } catch (e) {
      debugPrint('getPrescriptionsByCustomer Error: $e');
      return [];
    }
  }  /// Fetch pending prescriptions for a vendor
  Future<List<Map<String, dynamic>>> getPendingPrescriptionsForVendor(
      String vendorId) async {
    try {
      final vId = int.tryParse(vendorId) ?? vendorId;
      final response = await _supabase
          .from('prescriptions')
          .select()
          .eq('vendor_id', vId)
          .eq('status', 'pending')
          .order('uploaded_at', ascending: true);

      // The app stores the photo's path in the private `prescriptions`
      // bucket; turn it into a short-lived link the pharmacy can open.
      final rows = List<Map<String, dynamic>>.from(response);
      for (final r in rows) {
        final stored = (r['prescription_image_url'] ?? r['image_url'] ?? '').toString();
        r['view_url'] = await viewUrl(stored) ?? '';
      }
      return rows;
    } catch (e) {
      debugPrint('getPendingPrescriptionsForVendor Error: $e');
      return [];
    }
  }

  /// Approve Prescription
  Future<bool> approvePrescription(
    String prescriptionId,
    String vendorId,
    String? notes,
  ) async {
    final server = await _reviewOnServer(prescriptionId, approve: true, notes: notes);
    if (server != null) return server;
    try {
      final pId = int.tryParse(prescriptionId) ?? prescriptionId;
      final vId = int.tryParse(vendorId) ?? vendorId;

      final updated = await _supabase
          .from('prescriptions')
          .update({
            'status': 'approved',
            'vendor_notes': notes,
            'reviewed_at': DateTime.now().toUtc().toIso8601String(),
            'reviewed_by': vId,
          })
          .eq('id', pId)
          .select('order_id, vendor_order_id, customer_id')
          .maybeSingle();

      // Synchronize order status
      final orderId = updated?['order_id'];
      if (orderId != null) {
        try {
          await _supabase.from('orders').update({
            'prescription_status': 'approved',
          }).eq('id', orderId);
        } catch (_) {}
      }

      final vendorOrderId = updated?['vendor_order_id'];
      if (vendorOrderId != null) {
        await _supabase
            .from('vendor_orders')
            .update({
              'status': 'pending',
              'prescription_id': pId,
            })
            .eq('id', vendorOrderId)
            .eq('vendor_id', vId);
      }

      final custId = updated?['customer_id'];
      if (custId != null) {
        try {
          await _supabase.from('notifications').insert({
            'user_id': custId,
            'title': 'Prescription Approved! 🩺',
            'message': 'Your prescription has been reviewed and approved by the pharmacy.',
            'type': 'order',
          });
        } catch (_) {}
      }

      return true;
    } catch (e) {
      debugPrint('approvePrescription Error: $e');
      return false;
    }
  }

  /// Reject Prescription
  Future<bool> rejectPrescription(
    String prescriptionId,
    String vendorId,
    String reason,
  ) async {
    final server = await _reviewOnServer(prescriptionId, approve: false, notes: reason);
    if (server != null) return server;
    try {
      final pId = int.tryParse(prescriptionId) ?? prescriptionId;
      final vId = int.tryParse(vendorId) ?? vendorId;

      final updated = await _supabase
          .from('prescriptions')
          .update({
            'status': 'rejected',
            'vendor_notes': reason,
            'reviewed_at': DateTime.now().toUtc().toIso8601String(),
            'reviewed_by': vId,
          })
          .eq('id', pId)
          .select('order_id, vendor_order_id, customer_id')
          .maybeSingle();

      // Synchronize order status
      final orderId = updated?['order_id'];
      if (orderId != null) {
        try {
          await _supabase.from('orders').update({
            'prescription_status': 'rejected',
          }).eq('id', orderId);
        } catch (_) {}
      }

      final vendorOrderId = updated?['vendor_order_id'];
      if (vendorOrderId != null) {
        await _supabase
            .from('vendor_orders')
            .update({'status': 'prescription_rejected'})
            .eq('id', vendorOrderId)
            .eq('vendor_id', vId);
      }

      final custId = updated?['customer_id'];
      if (custId != null) {
        try {
          await _supabase.from('notifications').insert({
            'user_id': custId,
            'title': 'Prescription Rejected',
            'message': 'Your prescription could not be approved by the pharmacy. Reason: $reason',
            'type': 'order',
          });
        } catch (_) {}
      }

      return true;
    } catch (e) {
      debugPrint('rejectPrescription Error: $e');
      return false;
    }
  }
}