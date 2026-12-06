class UserModel {
  final String id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final String verificationStatus;
  final String? profileImage;
  final String? cnic;
  final String? cnicImageUrl;
  final String? rejectionReason;
  final String? cnicFrontPath;
  final String? cnicBackPath;
  final String accountStatus; // active | suspended | blocked
  final String? statusReason;
  final String? storeName;

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    required this.role,
    required this.verificationStatus,
    this.profileImage,
    this.cnic,
    this.cnicImageUrl,
    this.rejectionReason,
    this.cnicFrontPath,
    this.cnicBackPath,
    this.accountStatus = 'active',
    this.statusReason,
    this.storeName,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? 'Unknown',
      email: json['email'] ?? '',
      phone: json['phone'],
      role: json['role'] ?? 'customer',
      verificationStatus: json['verification_status'] ?? 'pending',
      profileImage: json['profile_image'],
      cnic: json['cnic'],
      cnicImageUrl: json['cnic_image_url'],
      rejectionReason: json['rejection_reason'],
      cnicFrontPath: json['cnic_front_path'],
      cnicBackPath: json['cnic_back_path'],
      accountStatus: json['account_status']?.toString() ?? 'active',
      statusReason: json['status_reason']?.toString(),
      storeName: json['store_name']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'role': role,
      'verification_status': verificationStatus,
      'profile_image': profileImage,
      'cnic': cnic,
      'cnic_image_url': cnicImageUrl,
      'rejection_reason': rejectionReason,
      'cnic_front_path': cnicFrontPath,
      'cnic_back_path': cnicBackPath,
      'account_status': accountStatus,
      'status_reason': statusReason,
      'store_name': storeName,
    };
  }

  UserModel copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? role,
    String? verificationStatus,
    String? profileImage,
    String? cnic,
    String? cnicImageUrl,
    String? rejectionReason,
    String? cnicFrontPath,
    String? cnicBackPath,
    String? accountStatus,
    String? statusReason,
    String? storeName,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      profileImage: profileImage ?? this.profileImage,
      cnic: cnic ?? this.cnic,
      cnicImageUrl: cnicImageUrl ?? this.cnicImageUrl,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      cnicFrontPath: cnicFrontPath ?? this.cnicFrontPath,
      cnicBackPath: cnicBackPath ?? this.cnicBackPath,
      accountStatus: accountStatus ?? this.accountStatus,
      statusReason: statusReason ?? this.statusReason,
      storeName: storeName ?? this.storeName,
    );
  }

  bool get isRestricted => accountStatus == 'suspended' || accountStatus == 'blocked';

  bool get hasCnicImages =>
      (cnicFrontPath ?? '').isNotEmpty && (cnicBackPath ?? '').isNotEmpty;
}