import '../utils/value_parsing.dart';

class OrderModel {
  final String id;
  final String userId;
  final String? vendorId;
  final String? riderId;
  final double amount;
  final double? fare;
  final double subtotalAmount;
  final double submissionFee;
  final double couponDiscount;
  final double companyCommission;
  final double riderEarning;
  final String orderStatus;
  final String paymentMethod;
  final String paymentStatus;
  final String commissionStatus;
  final String? deliveryAddress;

  final bool isGift;
  final String? recipientName;
  final String? recipientPhone;
  final String? giftMessage;

  final DateTime? createdAt;

  OrderModel({
    required this.id,
    required this.userId,
    this.vendorId,
    this.riderId,
    required this.amount,
    this.fare,
    this.subtotalAmount = 0,
    this.submissionFee = 0,
    this.couponDiscount = 0,
    this.companyCommission = 0,
    this.riderEarning = 0,
    required this.orderStatus,
    required this.paymentMethod,
    this.paymentStatus = 'pending',
    this.commissionStatus = 'pending',
    this.deliveryAddress,
    this.isGift = false,
    this.recipientName,
    this.recipientPhone,
    this.giftMessage,
    this.createdAt,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    return OrderModel(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      vendorId: json['vendor_id']?.toString(),
      riderId: json['rider_id']?.toString(),
      amount: asDouble(json['amount']),
      fare: json['fare'] != null ? asDouble(json['fare']) : (json['delivery_fee'] != null ? asDouble(json['delivery_fee']) : null),
      subtotalAmount: asDouble(json['subtotal_amount']),
      submissionFee: asDouble(json['submission_fee']),
      couponDiscount: asDouble(json['coupon_discount']),
      companyCommission: asDouble(json['company_commission']),
      riderEarning: asDouble(json['rider_earning']),
      orderStatus: json['order_status'] ?? 'placed',
      paymentMethod: json['payment_method'] ?? 'COD',
      paymentStatus: (json['payment_status'] ?? 'pending').toString(),
      commissionStatus: (json['commission_status'] ?? 'pending').toString(),
      deliveryAddress: json['delivery_address'],
      isGift: json['is_gift'] ?? false,
      recipientName: json['recipient_name'],
      recipientPhone: json['recipient_phone'],
      giftMessage: json['gift_message'],
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'vendor_id': vendorId,
      'rider_id': riderId,
      'amount': amount,
      'fare': fare,
      'subtotal_amount': subtotalAmount,
      'submission_fee': submissionFee,
      'coupon_discount': couponDiscount,
      'company_commission': companyCommission,
      'rider_earning': riderEarning,
      'order_status': orderStatus,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      'commission_status': commissionStatus,
      'delivery_address': deliveryAddress,
      'is_gift': isGift,
      'recipient_name': recipientName,
      'recipient_phone': recipientPhone,
      'gift_message': giftMessage,
    };
  }
}
