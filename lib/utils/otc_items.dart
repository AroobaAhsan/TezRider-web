/// Pharmacy items sold without a prescription (masks, bandages ...).
/// Used to pre-set the vendor's "Prescription required" switch; the vendor
/// can still change it. Same list as the mobile app and tez_is_otc_name() in
/// migrations/prescription_mandatory_medicine_migration.sql.
class OtcItems {
  OtcItems._();

  static const keywords = <String>[
    'mask', 'bandage', 'band-aid', 'band aid', 'plaster', 'gauze', 'cotton', 'crepe',
    'sanitizer', 'sanitiser', 'hand wash', 'handwash', 'soap', 'dettol', 'savlon', 'antiseptic',
    'glove', 'thermometer', 'tissue', 'wipes', 'diaper', 'pampers', 'sanitary', 'pad',
    'shampoo', 'lotion', 'moisturi', 'sunblock', 'sunscreen', 'lip balm', 'vaseline',
    'toothpaste', 'toothbrush', 'mouthwash', 'condom', 'syringe', 'bp monitor',
    'glucometer', 'test strip', 'ors', 'vitamin',
  ];

  static bool isOverTheCounter(String name) {
    final n = ' ${name.toLowerCase()} ';
    return keywords.any((k) => k == 'ors' || k == 'pad' ? RegExp('\\b$k\\b').hasMatch(n) : n.contains(k));
  }
}
