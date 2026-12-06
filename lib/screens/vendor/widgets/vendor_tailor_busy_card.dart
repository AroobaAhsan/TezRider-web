import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../controllers/vendor_controller.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/engaging_ui.dart';

/// Tailors: "Busy / No more bookings" (Eid rush, holidays).
///
/// Saved on `tailoring_vendor_profiles` (is_active, busy_until, busy_reason,
/// avg_days), the same row the mobile app writes. Customers see the shop as
/// busy and the server refuses bookings up to `busy_until`
/// (migrations/tailor_busy_and_store_hours.sql).
class VendorTailorBusyCard extends StatelessWidget {
  final String storeName;
  final VendorController vendorCtrl;

  const VendorTailorBusyCard({super.key, required this.storeName, required this.vendorCtrl});

  SupabaseClient get _db => Supabase.instance.client;

  @override
  Widget build(BuildContext context) {
    return PortalSurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Row(
        children: [
          const EngagingIconBadge(icon: Icons.event_busy_rounded, color: AppColors.warning, size: 40, iconSize: 20),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Eid / Holiday Busy Mode',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.textPrimary),
                ),
                SizedBox(height: 2),
                Text(
                  'Mark busy during Eid rush or holidays so customers see updated delivery dates.',
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () => _openSheet(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.catTailoring,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            child: const Text('Configure', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _openSheet(BuildContext context) async {
    final vid = vendorCtrl.currentVendorId.value;
    if (vid == null) {
      Get.snackbar('Please wait', 'Your store is still loading. Try again in a moment.',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    bool accepting = true;
    String busyReason = '';
    DateTime? busyUntil;
    int avgDays = 4;

    // The server copy is what customers see.
    try {
      final row = await _db
          .from('tailoring_vendor_profiles')
          .select('is_active, busy_until, busy_reason, avg_days')
          .eq('vendor_id', vid)
          .maybeSingle();
      if (row != null) {
        accepting = row['is_active'] != false;
        busyReason = (row['busy_reason'] ?? '').toString();
        avgDays = (row['avg_days'] as num?)?.toInt() ?? avgDays;
        busyUntil = row['busy_until'] == null ? null : DateTime.tryParse(row['busy_until'].toString());
      }
    } catch (_) {}

    if (!context.mounted) return;
    final reasonCtrl = TextEditingController(text: busyReason);
    const dayOptions = [2, 3, 4, 5, 6, 7, 10];
    if (!dayOptions.contains(avgDays)) avgDays = 4;

    await Get.dialog(
      StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Tailoring Shop Availability & Eid / Holiday Rush',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Accepting Stitching Orders',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    subtitle: Text(accepting ? 'Customers can place bookings' : 'Marked as Holiday Closed'),
                    value: accepting,
                    activeTrackColor: AppColors.primary,
                    onChanged: (v) => setS(() => accepting = v),
                  ),
                  const SizedBox(height: 8),
                  const Text('Quick Holiday / Rush Presets', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    ActionChip(
                      label: const Text('Eid-ul-Fitr Rush', style: TextStyle(fontSize: 11)),
                      onPressed: () => setS(() {
                        reasonCtrl.text = 'Eid-ul-Fitr / Festive Rush';
                        busyUntil ??= DateTime.now().add(const Duration(days: 7));
                        avgDays = 7;
                      }),
                    ),
                    ActionChip(
                      label: const Text('Eid-ul-Adha Holidays', style: TextStyle(fontSize: 11)),
                      onPressed: () => setS(() {
                        reasonCtrl.text = 'Eid-ul-Adha Holidays';
                        busyUntil ??= DateTime.now().add(const Duration(days: 5));
                        avgDays = 6;
                      }),
                    ),
                    ActionChip(
                      label: const Text('Clear Busy', style: TextStyle(fontSize: 11)),
                      onPressed: () => setS(() {
                        reasonCtrl.clear();
                        busyUntil = null;
                        avgDays = 4;
                      }),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Busy / Holiday Reason (Optional)',
                      hintText: 'e.g. Eid-ul-Fitr Rush — extra 3 days',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final p = await showDatePicker(
                            context: ctx,
                            initialDate: busyUntil ?? DateTime.now().add(const Duration(days: 5)),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 60)),
                          );
                          if (p != null) setS(() => busyUntil = p);
                        },
                        icon: const Icon(Icons.date_range_rounded, size: 16),
                        label: Text(
                          busyUntil == null
                              ? 'Set Busy Until Date'
                              : 'Busy until ${busyUntil!.day}/${busyUntil!.month}/${busyUntil!.year}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    DropdownButton<int>(
                      value: avgDays,
                      items: dayOptions.map((d) => DropdownMenuItem(value: d, child: Text('$d days'))).toList(),
                      onChanged: (v) {
                        if (v != null) setS(() => avgDays = v);
                      },
                    ),
                  ]),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: () async {
                final busyStr = busyUntil == null ? null : _date(busyUntil!);
                final base = {'vendor_id': vid, 'shop_name': storeName, 'is_active': accepting};
                var saved = true;
                try {
                  await _db.from('tailoring_vendor_profiles').upsert({
                    ...base,
                    'busy_until': busyStr,
                    'busy_reason': reasonCtrl.text.trim().isEmpty ? null : reasonCtrl.text.trim(),
                    'avg_days': avgDays,
                  }, onConflict: 'vendor_id');
                } catch (_) {
                  // Busy columns not migrated yet: keep the old behaviour.
                  try {
                    await _db.from('tailoring_vendor_profiles').upsert({
                      ...base,
                      'holiday_dates': busyStr != null ? [busyStr] : [],
                    }, onConflict: 'vendor_id');
                  } catch (e) {
                    saved = false;
                    debugPrint('Tailor busy save failed: $e');
                  }
                }
                Get.back();
                Get.snackbar(
                  saved ? 'Saved' : 'Not saved',
                  saved ? 'Tailoring holiday / busy status updated.' : 'Could not save. Please try again.',
                  backgroundColor: saved ? AppColors.success : AppColors.error,
                  colorText: Colors.white,
                  snackPosition: SnackPosition.BOTTOM,
                );
              },
              child: const Text('Save Availability'),
            ),
          ],
        ),
      ),
    );
  }
}
