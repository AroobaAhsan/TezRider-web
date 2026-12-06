/// Field validation & formatting helpers matching the TezRider mobile app's
/// vendor registration flow.
class VendorSignupValidator {
  static bool isValidEmail(String email) =>
      RegExp(r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$')
          .hasMatch(email.trim());

  static bool isValidCnic(String input) {
    final clean = input.replaceAll('-', '').trim();
    return RegExp(r'^\d{13}$').hasMatch(clean);
  }

  static String formatCnic(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 13) return input.trim();
    return '${digits.substring(0, 5)}-${digits.substring(5, 12)}-${digits.substring(12)}';
  }
}
