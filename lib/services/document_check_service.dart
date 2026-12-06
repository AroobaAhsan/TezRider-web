import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


enum DocCheckStatus { ok, rejected, unavailable }

class DocCheck {
  final DocCheckStatus status;
  final String? message;
  /// Number printed on the document (plate / licence number), if read.
  final String? number;
  final DateTime? expiry;
  const DocCheck(this.status, {this.message, this.number, this.expiry});
}

/// First-line automatic check of a rider's vehicle registration document or
/// driving licence photo (edge function `verify-document`). An admin still
/// reviews every document; when the check service is unreachable the upload
/// is allowed and goes to admin review as before.
class DocumentCheckService {
  static final _db = Supabase.instance.client;

  static const _labels = {
    'vehicle_registration': 'vehicle registration document',
    'driving_licence': 'driving licence',
  };

  /// Letters and digits only, upper-case: "lea-1234" -> "LEA1234".
  static String normalise(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static Future<DocCheck> check({
    required String type, // vehicle_registration | driving_licence
    required Uint8List bytes,
    required String fileName,
    String? enteredNumber,
  }) async {
    final label = _labels[type] ?? 'document';
    try {
      final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'jpg';
      final mime = ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg';
      // Portal (web) sends the photo as picked; the 5 MB document limit applies.

      final res = await _db.functions.invoke('verify-document', body: {
        'type': type,
        'image': base64Encode(bytes),
        'mime': mime,
      });
      final d = res.data;
      if (res.status != 200 || d is! Map) return const DocCheck(DocCheckStatus.unavailable);

      if (d['is_document'] != true) {
        final why = (d['reason'] ?? '').toString();
        return DocCheck(DocCheckStatus.rejected,
            message: 'This does not look like a $label. Please upload a clear photo of your real $label.'
                '${why.isNotEmpty ? '\n($why)' : ''}');
      }
      if (d['readable'] == false) {
        return DocCheck(DocCheckStatus.rejected,
            message: 'The $label photo is too blurry, dark or cropped. Retake it in good light with all text visible.');
      }
      final number = (d['number'] as String?)?.trim();
      final entered = enteredNumber?.trim() ?? '';
      if (number != null && number.isNotEmpty && entered.isNotEmpty && normalise(number) != normalise(entered)) {
        return DocCheck(DocCheckStatus.rejected,
            number: number,
            message: type == 'vehicle_registration'
                ? 'The number plate on the document ($number) does not match the number plate you entered ($entered).'
                : 'The licence number on the card ($number) does not match the number you entered ($entered).');
      }
      return DocCheck(DocCheckStatus.ok,
          number: number, expiry: DateTime.tryParse((d['expiry'] ?? '').toString()));
    } catch (e) {
      debugPrint('DocumentCheckService unavailable: $e');
      return const DocCheck(DocCheckStatus.unavailable);
    }
  }
}
