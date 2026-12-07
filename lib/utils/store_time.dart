import 'package:flutter/material.dart';

TimeOfDay parseStoreTime(String t) {
  final p = t.split(':');
  return TimeOfDay(hour: int.tryParse(p.first) ?? 9, minute: p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
}

String formatStoreTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
