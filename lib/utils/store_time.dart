import 'package:flutter/material.dart';

/// Store opening / closing times are stored as "HH:mm" text.

/// Parses a stored "HH:mm" store time (falls back to 09:00).
TimeOfDay parseStoreTime(String t) {
  final p = t.split(':');
  return TimeOfDay(hour: int.tryParse(p.first) ?? 9, minute: p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
}

/// Formats a time as the zero-padded "HH:mm" string the database stores.
String formatStoreTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
