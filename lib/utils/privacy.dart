class Privacy {
  Privacy._();

  static String maskCnic(String? cnic) {
    final d = (cnic ?? '').replaceAll(RegExp(r'\D'), '');
    if (d.length != 13) return '*************';
    return '${d.substring(0, 5)}-*******-${d.substring(12)}';
  }

  static final _cnicDigits = RegExp(r'^\d{13}$');

  static bool isValidCnic(String input) =>
      _cnicDigits.hasMatch(input.replaceAll('-', '').trim());

  static String formatCnic(String input) {
    final d = input.replaceAll(RegExp(r'\D'), '');
    if (d.length != 13) return input.trim();
    return '${d.substring(0, 5)}-${d.substring(5, 12)}-${d.substring(12)}';
  }
}