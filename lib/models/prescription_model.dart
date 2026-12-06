class PrescriptionModel {
  final String? id;
  final String? orderId;
  final String? vendorOrderId;
  final String? customerId;
  final String? productId;
  final String prescriptionImageUrl;
  final String status; // pending, approved, rejected, not_required
  final String? vendorNotes;
  final bool customerDeclarationAccepted;
  final DateTime? declarationTimestamp;
  final DateTime? uploadedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;

  PrescriptionModel({
    this.id,
    this.orderId,
    this.vendorOrderId,
    this.customerId,
    this.productId,
    required this.prescriptionImageUrl,
    this.status = 'pending',
    this.vendorNotes,
    this.customerDeclarationAccepted = false,
    this.declarationTimestamp,
    this.uploadedAt,
    this.reviewedAt,
    this.reviewedBy,
  });

  factory PrescriptionModel.fromJson(Map<String, dynamic> json) {
    return PrescriptionModel(
      id: json['id']?.toString(),
      orderId: (json['order_id'] ?? json['orderid'])?.toString(),
      vendorOrderId: json['vendor_order_id']?.toString(),
      customerId: (json['customer_id'] ?? json['customerid'])?.toString(),
      productId: (json['product_id'] ?? json['medicine_id'])?.toString(),
      prescriptionImageUrl: json['prescription_image_url'] ?? json['image_url'] ?? '',
      status: json['status'] ?? 'pending',
      vendorNotes: json['vendor_notes'],
      customerDeclarationAccepted: json['customer_declaration_accepted'] == true ||
          json['declaration_accepted'] == true,
      declarationTimestamp: json['declaration_timestamp'] != null
          ? DateTime.tryParse(json['declaration_timestamp'])
          : null,
      uploadedAt: json['uploaded_at'] != null ? DateTime.tryParse(json['uploaded_at']) : null,
      reviewedAt: json['reviewed_at'] != null ? DateTime.tryParse(json['reviewed_at']) : null,
      reviewedBy: json['reviewed_by']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order_id': orderId,
      'vendor_order_id': vendorOrderId,
      'customer_id': customerId,
      'product_id': productId,
      'prescription_image_url': prescriptionImageUrl,
      'status': status,
      'vendor_notes': vendorNotes,
      'customer_declaration_accepted': customerDeclarationAccepted,
      'declaration_timestamp': declarationTimestamp?.toIso8601String(),
      'uploaded_at': uploadedAt?.toIso8601String(),
      'reviewed_at': reviewedAt?.toIso8601String(),
      'reviewed_by': reviewedBy,
    };
  }

  PrescriptionModel copyWith({
    String? id,
    String? orderId,
    String? vendorOrderId,
    String? customerId,
    String? productId,
    String? prescriptionImageUrl,
    String? status,
    String? vendorNotes,
    bool? customerDeclarationAccepted,
    DateTime? declarationTimestamp,
    DateTime? uploadedAt,
    DateTime? reviewedAt,
    String? reviewedBy,
  }) {
    return PrescriptionModel(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      vendorOrderId: vendorOrderId ?? this.vendorOrderId,
      customerId: customerId ?? this.customerId,
      productId: productId ?? this.productId,
      prescriptionImageUrl: prescriptionImageUrl ?? this.prescriptionImageUrl,
      status: status ?? this.status,
      vendorNotes: vendorNotes ?? this.vendorNotes,
      customerDeclarationAccepted: customerDeclarationAccepted ?? this.customerDeclarationAccepted,
      declarationTimestamp: declarationTimestamp ?? this.declarationTimestamp,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      reviewedBy: reviewedBy ?? this.reviewedBy,
    );
  }

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
}
