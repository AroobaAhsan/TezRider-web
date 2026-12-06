import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MediaUploadResult {
  final String? value;
  final String? error;
  const MediaUploadResult.ok(this.value) : error = null;
  const MediaUploadResult.fail(this.error) : value = null;
  bool get ok => error == null;
}

class ProfileMediaService {
  ProfileMediaService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static const publicBucket = 'avatars';
  static const privateBucket = 'cnic-documents';

  /// Rider vehicle papers (driving licence, vehicle registration) have their
  /// own private bucket; CNIC images stay in [privateBucket].
  static const riderDocsBucket = 'rider-documents';
  static const _riderDocKinds = {'licence_doc', 'vehicle_doc'};

  static String bucketForKind(String kind) =>
      _riderDocKinds.contains(kind) ? riderDocsBucket : privateBucket;

  /// Bucket of a stored path, from its file name (`<kind>_<time>.<ext>`).
  static String bucketForPath(String path) {
    final file = path.split('/').last;
    return _riderDocKinds.any((k) => file.startsWith('${k}_')) ? riderDocsBucket : privateBucket;
  }
  static const maxAvatarBytes = 3 * 1024 * 1024;
  static const maxDocumentBytes = 5 * 1024 * 1024;
  static const allowedImageExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  static String extOf(String nameOrExt) {
    final e = (nameOrExt.contains('.') ? nameOrExt.split('.').last : nameOrExt).toLowerCase().trim();
    return e == 'jpeg' ? 'jpg' : e;
  }

  static String _mime(String ext) =>
      ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');

  static String? validateImage(Uint8List bytes, String name, {required int maxBytes}) {
    if (bytes.isEmpty) return 'The selected picture is empty. Please choose another one.';
    if (!allowedImageExtensions.contains(extOf(name))) {
      return 'Please use a JPG, PNG or WEBP picture.';
    }
    if (bytes.length > maxBytes) {
      return 'The picture is larger than ${maxBytes ~/ (1024 * 1024)} MB. Choose a smaller one or retake it.';
    }
    return null;
  }

  static Future<MediaUploadResult> uploadPublicImage({
    required dynamic userId,
    required Uint8List bytes,
    required String fileName,
    required String kind,
  }) async {
    final invalid = validateImage(bytes, fileName, maxBytes: maxAvatarBytes);
    if (invalid != null) return MediaUploadResult.fail(invalid);
    final ext = extOf(fileName);
    final path = '$userId/${kind}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    try {
      await _db.storage.from(publicBucket).uploadBinary(
            path,
            bytes,
            // Every upload gets a new file name, so it can be cached for a year.
            fileOptions: FileOptions(contentType: _mime(ext), upsert: true, cacheControl: '31536000'),
          );
      return MediaUploadResult.ok(_db.storage.from(publicBucket).getPublicUrl(path));
    } on StorageException catch (e) {
      debugPrint('Public image upload failed: ${e.statusCode} ${e.message}');
      return MediaUploadResult.fail(_friendly(e.message));
    } catch (e) {
      debugPrint('Public image upload failed: $e');
      return const MediaUploadResult.fail('Upload failed. Check your internet connection and try again.');
    }
  }

  static Future<void> removePublicImage(String? url) async {
    if (url == null || url.isEmpty) return;
    final marker = '/object/public/$publicBucket/';
    final i = url.indexOf(marker);
    if (i == -1) return;
    final path = Uri.decodeComponent(url.substring(i + marker.length).split('?').first);
    try {
      await _db.storage.from(publicBucket).remove([path]);
    } catch (_) {}
  }

  static Future<MediaUploadResult> uploadPrivateDocument({
    required dynamic userId,
    required Uint8List bytes,
    required String fileName,
    required String kind,
  }) async {
    final invalid = validateImage(bytes, fileName, maxBytes: maxDocumentBytes);
    if (invalid != null) return MediaUploadResult.fail(invalid);
    final ext = extOf(fileName);
    final path = 'user_$userId/${kind}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    try {
      try {
        await _db.storage.from(bucketForKind(kind)).uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: _mime(ext), upsert: false),
            );
      } on StorageException catch (e) {
        // rider-documents bucket not created yet: keep using the old bucket.
        if (bucketForKind(kind) == privateBucket || !e.message.toLowerCase().contains('bucket not found')) {
          rethrow;
        }
        await _db.storage.from(privateBucket).uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: _mime(ext), upsert: false),
            );
      }
      return MediaUploadResult.ok(path);
    } on StorageException catch (e) {
      debugPrint('Private document upload failed: ${e.statusCode} ${e.message}');
      return MediaUploadResult.fail(_friendly(e.message));
    } catch (e) {
      debugPrint('Private document upload failed: $e');
      return const MediaUploadResult.fail('Upload failed. Check your internet connection and try again.');
    }
  }

  static Future<String?> signedDocumentUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http')) return path;
    final first = bucketForPath(path);
    // Older licence / vehicle files were saved in cnic-documents.
    // (Signing fails for a file that is not in the bucket, so the next is tried.)
    for (final bucket in {first, privateBucket}) {
      try {
        return await _db.storage.from(bucket).createSignedUrl(path, 300);
      } catch (_) {}
    }
    return null;
  }

  static String _friendly(String raw) {
    final m = raw.toLowerCase();
    if (m.contains('bucket not found')) {
      return 'Picture storage is not set up yet. Please contact support.';
    }
    if (m.contains('row-level security') || m.contains('unauthorized') || m.contains('403')) {
      return 'You are not allowed to upload here. Please sign in again.';
    }
    if (m.contains('payload too large') || m.contains('size')) {
      return 'The picture is too large. Choose a smaller one.';
    }
    if (m.contains('mime') || m.contains('type')) {
      return 'This file type is not supported. Use JPG, PNG or WEBP.';
    }
    return 'Upload failed. Please try again.';
  }
}
