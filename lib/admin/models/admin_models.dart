import '../../services/financial_service.dart';
import '../../utils/value_parsing.dart';

/// Admin-side models. They parse ids defensively (bigint ids arrive as int).

class AdminOrder {
  final String id, userId;
  final String? vendorId, riderId, address, cancelReason;
  final double amount, fare, subtotalAmount, submissionFee, couponDiscount;
  final double companyCommission, riderEarning, commissionRateCompany, commissionRateRider;
  final String status, paymentMethod, paymentStatus, commissionStatus, submissionFeeType;
  final bool isGift;
  final DateTime? createdAt;

  AdminOrder({
    required this.id,
    required this.userId,
    this.vendorId,
    this.riderId,
    required this.amount,
    required this.fare,
    this.subtotalAmount = 0,
    this.submissionFee = 0,
    this.couponDiscount = 0,
    this.companyCommission = 0,
    this.riderEarning = 0,
    this.commissionRateCompany = 10,
    this.commissionRateRider = 90,
    required this.status,
    required this.paymentMethod,
    this.paymentStatus = 'pending',
    this.commissionStatus = 'pending',
    this.submissionFeeType = 'percentage',
    this.address,
    this.cancelReason,
    this.isGift = false,
    this.createdAt,
  });

  factory AdminOrder.fromJson(Map<String, dynamic> j) => AdminOrder(
        id: asString(j['id']),
        userId: asString(j['user_id']),
        vendorId: j['vendor_id']?.toString(),
        riderId: j['rider_id']?.toString(),
        amount: asDouble(j['amount']),
        fare: asDouble(j['fare'] ?? j['delivery_fee']),
        subtotalAmount: asDouble(j['subtotal_amount']),
        submissionFee: asDouble(j['submission_fee']),
        couponDiscount: asDouble(j['coupon_discount']),
        companyCommission: asDouble(j['company_commission']),
        riderEarning: asDouble(j['rider_earning']),
        commissionRateCompany: j['commission_rate_company'] != null ? asDouble(j['commission_rate_company']) : 10,
        commissionRateRider: j['commission_rate_rider'] != null ? asDouble(j['commission_rate_rider']) : 90,
        status: asString(j['order_status']).isEmpty ? 'placed' : asString(j['order_status']).toLowerCase(),
        paymentMethod: asString(j['payment_method']).isEmpty ? 'COD' : asString(j['payment_method']),
        paymentStatus: asString(j['payment_status']).isEmpty ? 'pending' : asString(j['payment_status']).toLowerCase(),
        commissionStatus: asString(j['commission_status']).isEmpty ? 'pending' : asString(j['commission_status']).toLowerCase(),
        submissionFeeType: asString(j['submission_fee_type']).isEmpty ? 'percentage' : asString(j['submission_fee_type']).toLowerCase(),
        address: j['delivery_address']?.toString(),
        cancelReason: j['cancel_reason']?.toString(),
        isGift: j['is_gift'] == true,
        createdAt: asLocalDateTime(j['created_at']),
      );

  bool get isCancelled => status == 'cancelled';
  bool get isRefunded => status == 'refunded' || paymentStatus == 'refunded';
  bool get isFailedPayment => status == 'failed' || status == 'payment_failed' || paymentStatus == 'failed';
  bool get isVoidOrInactive => isCancelled || isRefunded || isFailedPayment;
  bool get isDeliveredEligible => status == 'delivered' && !isVoidOrInactive;
  bool get isFinal => status == 'delivered' || isVoidOrInactive;
  bool get isLive => !isFinal;

  CommissionBreakdown resolvedCommission(FeeConfig config) {
    if (isDeliveredEligible && commissionStatus == 'calculated' && (companyCommission > 0 || riderEarning > 0)) {
      return CommissionBreakdown(
        deliveryAmount: fare,
        companyCommission: companyCommission,
        riderEarning: riderEarning,
        companyRate: commissionRateCompany,
        riderRate: commissionRateRider,
        commissionStatus: commissionStatus,
        isEligible: true,
      );
    }
    return FinancialService.computeCommissionBreakdown(
      deliveryAmount: fare,
      orderStatus: status,
      paymentStatus: paymentStatus,
      config: config,
    );
  }
}

class AdminDispute {
  final String id, type, by, status;
  final String? orderId, description, resolution, resolutionNote;
  final String? userId, vendorId, riderId;
  final DateTime? createdAt;

  AdminDispute({
    required this.id,
    required this.type,
    required this.by,
    required this.status,
    this.orderId,
    this.description,
    this.resolution,
    this.resolutionNote,
    this.userId,
    this.vendorId,
    this.riderId,
    this.createdAt,
  });

  factory AdminDispute.fromJson(Map<String, dynamic> j) => AdminDispute(
        id: asString(j['id']),
        type: asString(j['type']).isEmpty ? 'Dispute' : asString(j['type']),
        by: asString(j['by']).isEmpty ? 'Unknown' : asString(j['by']),
        status: asString(j['status']).isEmpty ? 'Open' : asString(j['status']),
        orderId: j['order_id']?.toString(),
        description: j['description']?.toString(),
        resolution: j['resolution']?.toString(),
        resolutionNote: j['resolution_note']?.toString(),
        userId: (j['user_id'] ?? j['raised_by_id'] ?? j['customer_id'])?.toString(),
        vendorId: j['vendor_id']?.toString(),
        riderId: j['rider_id']?.toString(),
        createdAt: asLocalDateTime(j['created_at']),
      );

  bool get isOpen => status.toLowerCase() != 'resolved';
}

class AuditEntry {
  final String action;
  final String? oldValue, newValue, reason, adminEmail;
  final DateTime? createdAt;

  AuditEntry({
    required this.action,
    this.oldValue,
    this.newValue,
    this.reason,
    this.adminEmail,
    this.createdAt,
  });

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
        action: asString(j['action']),
        oldValue: j['old_value']?.toString(),
        newValue: j['new_value']?.toString(),
        reason: j['reason']?.toString(),
        adminEmail: j['admin_email']?.toString(),
        createdAt: asLocalDateTime(j['created_at']),
      );
}
