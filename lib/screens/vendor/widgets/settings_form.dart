import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';

/// Shared pieces of the vendor "Store Settings" and "Account Settings" pages.

/// Green app bar + centered, max 560px wide form list (or a spinner while loading).
class VendorSettingsScaffold extends StatelessWidget {
  final String title;
  final bool loading;
  final List<Widget> children;

  const VendorSettingsScaffold({
    super.key,
    required this.title,
    required this.loading,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(padding: const EdgeInsets.all(16), children: children),
              ),
            ),
    );
  }
}

/// White rounded card with a bold title, grouping related form fields.
class SettingsSectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const SettingsSectionCard({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 14),
          ...children,
        ]),
      );
}

/// Outlined text-field decoration with a leading icon.
InputDecoration settingsInputDecoration(String label, IconData icon, {String? hint, Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20),
      suffixIcon: suffix,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );

/// Button label that turns into a small white spinner while [busy].
class BusyButtonLabel extends StatelessWidget {
  final bool busy;
  final String label;
  const BusyButtonLabel({super.key, required this.busy, required this.label});

  @override
  Widget build(BuildContext context) => busy
      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
      : Text(label);
}
