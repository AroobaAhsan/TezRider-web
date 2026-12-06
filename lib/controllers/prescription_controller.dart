import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../models/prescription_model.dart';
import '../services/prescription_service.dart';

class PrescriptionController extends GetxController {
  final prescriptionService = PrescriptionService();

  var prescriptions = <PrescriptionModel>[].obs;
  var currentPrescription = Rx<PrescriptionModel?>(null);
  var isLoading = false.obs;
  var isUploading = false.obs;
  var pendingPrescriptions = <Map<String, dynamic>>[].obs;

  /// Upload prescription
  Future<bool> uploadPrescription({
    required String vendorOrderId,
    required String customerId,
    required String prescriptionImageUrl,
    String? orderId,
    String? vendorId,
    String? productId,
    bool customerDeclarationAccepted = false,
  }) async {
    try {
      isUploading.value = true;
      final result = await prescriptionService.uploadPrescription(
        vendorOrderId: vendorOrderId,
        customerId: customerId,
        prescriptionImageUrl: prescriptionImageUrl,
        orderId: orderId,
        vendorId: vendorId,
        productId: productId,
        customerDeclarationAccepted: customerDeclarationAccepted,
      );

      if (result != null) {
        currentPrescription.value = result;
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('PrescriptionController uploadPrescription error: $e');
      return false;
    } finally {
      isUploading.value = false;
    }
  }

  /// Record customer declaration for OTC medicines
  Future<bool> recordCustomerDeclaration({
    required String orderId,
    required String customerId,
    String? vendorId,
    String? productId,
  }) async {
    try {
      return await prescriptionService.recordCustomerDeclaration(
        orderId: orderId,
        customerId: customerId,
        vendorId: vendorId,
        productId: productId,
      );
    } catch (e) {
      debugPrint('PrescriptionController recordCustomerDeclaration error: $e');
      return false;
    }
  }

  /// Fetch prescriptions for customer
  Future<void> fetchCustomerPrescriptions(String customerId) async {
    try {
      isLoading.value = true;
      final presc = await prescriptionService.getPrescriptionsByCustomer(customerId);
      prescriptions.value = presc;
    } catch (e) {
      debugPrint('PrescriptionController fetchCustomerPrescriptions error: $e');
      prescriptions.value = [];
    } finally {
      isLoading.value = false;
    }
  }

  /// Fetch pending prescriptions for vendor
  Future<void> fetchPendingPrescriptions(String vendorId) async {
    try {
      isLoading.value = true;
      final pending = await prescriptionService.getPendingPrescriptionsForVendor(vendorId);
      pendingPrescriptions.value = pending;
    } catch (e) {
      debugPrint('PrescriptionController fetchPendingPrescriptions error: $e');
      pendingPrescriptions.value = [];
    } finally {
      isLoading.value = false;
    }
  }

  /// Approve prescription
  Future<bool> approvePrescription(
    String prescriptionId,
    String vendorId, {
    String? notes,
  }) async {
    try {
      isLoading.value = true;
      final result = await prescriptionService.approvePrescription(
        prescriptionId,
        vendorId,
        notes,
      );
      if (result) {
        // Refresh pending prescriptions
        final vendorIdStr = vendorId.toString();
        await fetchPendingPrescriptions(vendorIdStr);
      }
      return result;
    } catch (e) {
      debugPrint('PrescriptionController approvePrescription error: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  /// Reject prescription
  Future<bool> rejectPrescription(
    String prescriptionId,
    String vendorId,
    String reason,
  ) async {
    try {
      isLoading.value = true;
      final result = await prescriptionService.rejectPrescription(
        prescriptionId,
        vendorId,
        reason,
      );
      if (result) {
        // Refresh pending prescriptions
        final vendorIdStr = vendorId.toString();
        await fetchPendingPrescriptions(vendorIdStr);
      }
      return result;
    } catch (e) {
      debugPrint('PrescriptionController rejectPrescription error: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  /// Check if prescription is approved
  bool isPrescriptionApproved(String? vendorOrderId) {
    if (vendorOrderId == null) return false;
    final presc = prescriptions.firstWhereOrNull(
      (p) => p.vendorOrderId == vendorOrderId,
    );
    return presc?.isApproved ?? false;
  }

  /// Check if prescription is pending
  bool isPrescriptionPending(String? vendorOrderId) {
    if (vendorOrderId == null) return false;
    final presc = prescriptions.firstWhereOrNull(
      (p) => p.vendorOrderId == vendorOrderId,
    );
    return presc?.isPending ?? false;
  }

  /// Check if prescription is rejected
  bool isPrescriptionRejected(String? vendorOrderId) {
    if (vendorOrderId == null) return false;
    final presc = prescriptions.firstWhereOrNull(
      (p) => p.vendorOrderId == vendorOrderId,
    );
    return presc?.isRejected ?? false;
  }

  /// Clear prescription data
  void clearPrescriptionData() {
    currentPrescription.value = null;
    prescriptions.value = [];
    pendingPrescriptions.value = [];
  }
}
