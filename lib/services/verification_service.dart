import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AccountVerificationStatus { incomplete, pending, approved, rejected, expired, suspended }

extension AccountVerificationStatusX on AccountVerificationStatus {
  static AccountVerificationStatus parse(dynamic raw, {bool blocked = false}) {
    if (blocked) return AccountVerificationStatus.suspended;
    switch ((raw ?? '').toString().trim().toLowerCase()) {
      case 'approved':
      case 'verified':
      case 'active':
        return AccountVerificationStatus.approved;
      case 'rejected':
        return AccountVerificationStatus.rejected;
      case 'suspended':
        return AccountVerificationStatus.suspended;
      case 'pending':
      case 'pending_verification':
        return AccountVerificationStatus.pending;
      case 'expired':
        return AccountVerificationStatus.expired;
      default:
        return AccountVerificationStatus.incomplete;
    }
  }

  String get label => switch (this) {
        AccountVerificationStatus.incomplete => 'Profile Incomplete',
        AccountVerificationStatus.pending => 'Verification Pending',
        AccountVerificationStatus.approved => 'Verified',
        AccountVerificationStatus.rejected => 'Verification Rejected',
        AccountVerificationStatus.expired => 'Document Expired',
        AccountVerificationStatus.suspended => 'Account Suspended',
      };

  Color get color => switch (this) {
        AccountVerificationStatus.incomplete => const Color(0xFF6B7280),
        AccountVerificationStatus.pending => const Color(0xFFD97706),
        AccountVerificationStatus.approved => const Color(0xFF16A34A),
        AccountVerificationStatus.rejected => const Color(0xFFDC2626),
        AccountVerificationStatus.expired => const Color(0xFFEA580C),
        AccountVerificationStatus.suspended => const Color(0xFF7F1D1D),
      };

  IconData get icon => switch (this) {
        AccountVerificationStatus.incomplete => Icons.pending_actions_rounded,
        AccountVerificationStatus.pending => Icons.hourglass_top_rounded,
        AccountVerificationStatus.approved => Icons.verified_rounded,
        AccountVerificationStatus.rejected => Icons.cancel_rounded,
        AccountVerificationStatus.expired => Icons.event_busy_rounded,
        AccountVerificationStatus.suspended => Icons.block_rounded,
      };

  bool get canOperate => this == AccountVerificationStatus.approved;
}

class ProfileChecklistItem {
  final String key;
  final String label;
  final bool done;
  final bool required;
  const ProfileChecklistItem(this.key, this.label, {required this.done, this.required = true});
}

class VerificationDocument {
  final String type;

  final String status;
  final String? rejectionReason;
  final DateTime? expiresOn;

  final bool canReplace;
  final bool replacementRequested;

  const VerificationDocument({
    required this.type,
    required this.status,
    this.rejectionReason,
    this.expiresOn,
    this.canReplace = true,
    this.replacementRequested = false,
  });

  factory VerificationDocument.fromJson(Map<String, dynamic> j) => VerificationDocument(
        type: (j['doc_type'] ?? '').toString(),
        status: (j['status'] ?? 'missing').toString(),
        rejectionReason: j['rejection_reason']?.toString(),
        expiresOn: DateTime.tryParse((j['expires_on'] ?? '').toString()),
        canReplace: j['can_replace'] != false,
        replacementRequested: j['replacement_requested_at'] != null,
      );

  static const labels = <String, String>{
    'profile_photo': 'Profile photograph',
    'cnic': 'CNIC (front & back)',
    'driving_licence': 'Driving licence',
    'vehicle_registration': 'Vehicle registration document',
  };

  String get label => labels[type] ?? type.replaceAll('_', ' ');

  int? daysLeft(DateTime today) => expiresOn?.difference(DateUtils.dateOnly(today)).inDays;
}

class VerificationInfo {
  final dynamic userId;
  final String role;
  final AccountVerificationStatus status;
  final String? rejectionReason;
  final String? blockedReason;
  final List<String> missing;
  final List<Map<String, dynamic>> history;
  final List<VerificationDocument> documents;

  final String payoutStatus;

  final bool ready;

  VerificationDocument? document(String type) => documents.where((d) => d.type == type).firstOrNull;

  const VerificationInfo({
    required this.userId,
    required this.role,
    required this.status,
    this.rejectionReason,
    this.blockedReason,
    this.missing = const [],
    this.history = const [],
    this.documents = const [],
    this.payoutStatus = 'missing',
    this.ready = false,
  });

  factory VerificationInfo.fromJson(Map<String, dynamic> j) => VerificationInfo(
        userId: j['user_id'],
        role: (j['role'] ?? '').toString(),
        status: AccountVerificationStatusX.parse(j['status']),
        rejectionReason: j['rejection_reason']?.toString(),
        blockedReason: j['blocked_reason']?.toString(),
        missing: ((j['missing'] as List?) ?? const []).map((e) => e.toString()).toList(),
        history: ((j['history'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        documents: ((j['documents'] as List?) ?? const [])
            .map((e) => VerificationDocument.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        payoutStatus: (j['payout_status'] ?? 'missing').toString(),
        ready: j['ready'] == true,
      );
}

class VerificationService {
  VerificationService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static const missingLabels = <String, String>{
    'full_name': 'Full legal name',
    'phone': 'Phone number',
    'profile_picture': 'Profile picture',
    'cnic_number': 'Valid 13-digit CNIC number',
    'cnic_expired': 'CNIC has expired — update the expiry date / card',
    'cnic_front': 'CNIC front image',
    'cnic_back': 'CNIC back image',
    'residential_address': 'Residential address',
    'emergency_contact': 'Emergency contact number',
    'vehicle_type': 'Vehicle type',
    'vehicle_registration': 'Valid vehicle number plate',
    'vehicle_model': 'Vehicle model',
    'vehicle_color': 'Vehicle colour',
    'store_name': 'Store name',
    'store_address': 'Store address',
    'store_location': 'Store location on the map',
    'verification_documents': 'CNIC images or business registration document',
    'cnic_expiry': 'CNIC expiry date',
    'vehicle_registration_document': 'Vehicle registration document image',
    'driving_licence_number': 'Driving licence number',
    'driving_licence_image': 'Driving licence image',
    'driving_licence_expired': 'Driving licence has expired — upload the renewed licence',
    'business_category': 'Business category',
    'business_contact': 'Business contact number',
    'payout_account': 'Payout account (bank / JazzCash / Easypaisa)',
  };

  static Future<(bool, String)> requestReplacement(String docType, String reason) async {
    try {
      final res = await _db.rpc('request_document_replacement', params: {'p_doc_type': docType, 'p_reason': reason});
      final m = res is Map ? Map<String, dynamic>.from(res) : const <String, dynamic>{};
      return (m['success'] == true, (m['message'] ?? 'Request not sent.').toString());
    } catch (e) {
      return (false, 'Could not send the request. Please try again.');
    }
  }

  static String labelFor(String key) => missingLabels[key] ?? key.replaceAll('_', ' ');

  static bool _filled(String? v) => (v ?? '').trim().isNotEmpty;

  static bool isValidCnic(String? v) => RegExp(r'^\d{13}$').hasMatch((v ?? '').replaceAll(RegExp(r'\D'), ''));

  static bool vehicleNeedsRegistration(String? type) => (type ?? '').trim().isNotEmpty;

  static bool isValidPlate(String? v) {
    final t = (v ?? '').trim();
    final compact = t.replaceAll(RegExp(r'\s'), '').toUpperCase();
    return RegExp(r'^[A-Z0-9-]{4,12}$').hasMatch(compact) &&
        RegExp(r'[A-Za-z]').hasMatch(t) &&
        RegExp(r'[0-9]').hasMatch(t);
  }

  static List<ProfileChecklistItem> customerChecklist({
    required String? name,
    required String? phone,
    required bool hasPhoto,
    required bool hasAddress,
  }) =>
      [
        ProfileChecklistItem('full_name', 'Full name', done: _filled(name)),
        ProfileChecklistItem('phone', 'Phone number', done: _filled(phone)),
        ProfileChecklistItem('address', 'Delivery address', done: hasAddress),
        ProfileChecklistItem('profile_picture', 'Profile picture', done: hasPhoto, required: false),
      ];

  static List<ProfileChecklistItem> riderChecklist({
    required String? name,
    required String? phone,
    required bool hasPhoto,
    required String? cnic,
    required bool hasCnicFront,
    required bool hasCnicBack,
    required String? residentialAddress,
    required String? emergencyContact,
    required String? vehicleType,
    required String? vehicleRegistration,
    required String? vehicleModel,
    String? vehicleColor,
  }) {
    return [
      ProfileChecklistItem('personal', 'Personal details',
          done: _filled(name) && _filled(phone) && _filled(residentialAddress) && _filled(emergencyContact)),
      ProfileChecklistItem('profile_picture', 'Profile picture', done: hasPhoto),
      ProfileChecklistItem('cnic_number', 'CNIC number', done: isValidCnic(cnic)),
      ProfileChecklistItem('cnic_front', 'CNIC front image', done: hasCnicFront),
      ProfileChecklistItem('cnic_back', 'CNIC back image', done: hasCnicBack),
      ProfileChecklistItem('vehicle', 'Vehicle type, model, colour & number plate',
          done: _filled(vehicleType) &&
              _filled(vehicleModel) &&
              _filled(vehicleColor) &&
              isValidPlate(vehicleRegistration)),
    ];
  }

  static List<ProfileChecklistItem> vendorChecklist({
    required String? name,
    required String? phone,
    required bool hasOwnerPhoto,
    required String? storeName,
    required String? storeAddress,
    required bool hasStoreLocation,
    required String? cnic,
    required bool hasCnicFront,
    required bool hasCnicBack,
  }) =>
      // Vendors need the owner's CNIC (admin requirement); no business registration document.
      [
        ProfileChecklistItem('owner', 'Owner details', done: _filled(name) && _filled(phone)),
        ProfileChecklistItem('profile_picture', 'Owner profile picture', done: hasOwnerPhoto),
        ProfileChecklistItem('cnic_number', 'CNIC number', done: isValidCnic(cnic)),
        ProfileChecklistItem('cnic_front', 'CNIC front image', done: hasCnicFront),
        ProfileChecklistItem('cnic_back', 'CNIC back image', done: hasCnicBack),
        ProfileChecklistItem('store', 'Store information', done: _filled(storeName) && _filled(storeAddress)),
        ProfileChecklistItem('store_location', 'Store location', done: hasStoreLocation),
      ];

  static double completion(List<ProfileChecklistItem> items) {
    final counted = items.where((i) => i.required || i.done).toList();
    if (counted.isEmpty) return 1;
    return counted.where((i) => i.done).length / counted.length;
  }

  static bool allRequiredDone(List<ProfileChecklistItem> items) =>
      items.where((i) => i.required).every((i) => i.done);

  static Future<VerificationInfo?> load() async {
    try {
      final res = await _db.rpc('get_my_verification');
      if (res is Map && res['success'] == true) {
        return VerificationInfo.fromJson(Map<String, dynamic>.from(res));
      }
    } catch (e) {
      debugPrint('get_my_verification failed: $e');
    }
    return null;
  }

  static Future<(bool, String, List<String>)> submit() async {
    try {
      final res = await _db.rpc('submit_verification');
      if (res is Map) {
        final missing = ((res['missing'] as List?) ?? const []).map((e) => e.toString()).toList();
        return (res['success'] == true, (res['message'] ?? '').toString(), missing);
      }
      return (false, 'Unexpected response from server.', const <String>[]);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        return (
          false,
          'Verification is not set up yet. Run migrations/profile_verification_migration.sql in Supabase.',
          const <String>[]
        );
      }
      return (false, e.message, const <String>[]);
    } catch (_) {
      return (false, 'Network error. Please try again.', const <String>[]);
    }
  }
}
