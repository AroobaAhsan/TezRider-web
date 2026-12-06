import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Handles upload and (admin-only) viewing of CNIC images.
///
/// Images go to the PRIVATE bucket `cnic-documents`. We store only the object
/// *path* in the database, never a public URL. Admin gets short-lived signed
/// URLs, so a leaked link stops working after a few minutes.
enum CnicCheckStatus { ok, rejected, unavailable }

class CnicCheck {
  final CnicCheckStatus status;
  final String? message; // shown to the user when rejected
  final String? number; // 13 digits read from the card (front only)
  const CnicCheck(this.status, {this.message, this.number});
}

class CnicService {
  static const bucket = 'cnic-documents';
  static const maxBytes = 5 * 1024 * 1024; // 5 MB, also enforced by the bucket

  final _client = Supabase.instance.client;

  String _ext(String name) {
    final i = name.lastIndexOf('.');
    final e = i == -1 ? 'jpg' : name.substring(i + 1).toLowerCase();
    return const ['jpg', 'jpeg', 'png', 'webp'].contains(e) ? e : 'jpg';
  }

  String _mime(String ext) => ext == 'png'
      ? 'image/png'
      : ext == 'webp'
          ? 'image/webp'
          : 'image/jpeg';

  /// Uploads one side ("front" / "back") from raw bytes (works on Android,
  /// iOS and web). Returns the storage path or null.
  /// [ownerId] is just the folder name for this applicant.
  Future<String?> uploadSide({
    required Uint8List bytes,
    required String fileName,
    required String ownerId,
    required String side,
  }) async {
    try {
      if (bytes.length > maxBytes) return null;
      final ext = _ext(fileName);
      final path = '$ownerId/cnic_$side.$ext';
      await _client.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _mime(ext), upsert: false),
          );
      return path;
    } catch (e) {
      debugPrint('CnicService.uploadSide($side) error: $e');
      return null;
    }
  }

  /// Asks the `verify-cnic` Edge Function whether the photo is really a CNIC.
  /// If the check cannot run (function not deployed, no internet, AI quota),
  /// returns `unavailable` and signup continues; the admin still reviews
  /// every photo by hand.
  Future<CnicCheck> verifyImage({
    required Uint8List bytes,
    required String fileName,
    required String side,
  }) async {
    try {
      final res = await _client.functions.invoke('verify-cnic', body: {
        'image': base64Encode(bytes),
        'mime': _mime(_ext(fileName)),
      });
      final d = res.data;
      if (res.status != 200 || d is! Map) {
        return const CnicCheck(CnicCheckStatus.unavailable);
      }
      if (d['is_cnic'] != true) {
        return const CnicCheck(CnicCheckStatus.rejected,
            message:
                'This does not look like a CNIC. Please upload a clear photo of your CNIC card.');
      }
      final seen = d['side'];
      if (seen is String && seen != 'unknown' && seen != side) {
        return CnicCheck(CnicCheckStatus.rejected,
            message:
                'This looks like the $seen of the card, but you chose the $side. Please upload the correct side.');
      }
      if (d['blurry'] == true) {
        return const CnicCheck(CnicCheckStatus.rejected,
            message:
                'The photo is too blurry, dark or cropped. Retake it in good light with the whole card visible.');
      }
      return CnicCheck(CnicCheckStatus.ok, number: d['number'] as String?);
    } catch (e) {
      debugPrint('CnicService.verifyImage unavailable: $e');
      return const CnicCheck(CnicCheckStatus.unavailable);
    }
  }

  /// Admin only (enforced by storage RLS). Valid for 5 minutes.
  Future<String?> signedUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      return await _client.storage.from(bucket).createSignedUrl(path, 300);
    } catch (e) {
      debugPrint('CnicService.signedUrl error: $e');
      return null;
    }
  }

  /// True if another account already uses this CNIC number.
  Future<bool> cnicAlreadyUsed(String formattedCnic) async {
    try {
      final r = await _client
          .from('users')
          .select('id')
          .eq('cnic', formattedCnic)
          .limit(1);
      return (r as List).isNotEmpty;
    } catch (_) {
      return false; // DB unique index is the real guard
    }
  }
}