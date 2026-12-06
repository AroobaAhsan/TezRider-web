import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/admin_controller.dart';
import '../models/user_model.dart';
import '../services/cnic_service.dart';
import '../theme/app_theme.dart';
import 'image_zoom_dialog.dart';

/// Admin-only sheet: shows the applicant's real details + CNIC front/back so
/// the admin can compare the photo with the registered name and number.
class CnicReviewSheet extends StatefulWidget {
  final UserModel user;
  const CnicReviewSheet({super.key, required this.user});

  static Future<void> show(UserModel user) => Get.bottomSheet(
        CnicReviewSheet(user: user),
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
      );

  @override
  State<CnicReviewSheet> createState() => _CnicReviewSheetState();
}

class _CnicReviewSheetState extends State<CnicReviewSheet> {
  final _svc = CnicService();
  final _reason = TextEditingController();
  String? _frontUrl, _backUrl;
  bool _loadingImgs = true, _busy = false, _rejecting = false;

  UserModel get u => widget.user;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final f = await _svc.signedUrl(u.cnicFrontPath);
    final b = await _svc.signedUrl(u.cnicBackPath);
    if (!mounted) return;
    setState(() {
      _frontUrl = f;
      _backUrl = b;
      _loadingImgs = false;
    });
  }

  Future<void> _decide(bool approve) async {
    setState(() => _busy = true);
    final ok = await Get.find<AdminController>()
        .reviewUser(u, approve: approve, reason: _reason.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Get.back();
  }

  void _zoom(String url) => showImageZoomDialog(url);

  @override
  Widget build(BuildContext context) {
    final isPending = u.verificationStatus == 'pending';
    // Riders and vendors both upload CNIC photos (vendor_cnic_required_migration.sql).
    final needsImages = u.role == 'rider' || u.role == 'vendor';
    final canApprove = !needsImages || u.hasCnicImages;

    return DraggableScrollableSheet(
      initialChildSize: 0.88, maxChildSize: 0.95, minChildSize: 0.5,
      builder: (_, scroll) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ListView(
          controller: scroll,
          padding: EdgeInsets.fromLTRB(
              20, 12, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                    color: Colors.black12, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            Text(u.name,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('${u.role.toUpperCase()} application',
                style: const TextStyle(
                    fontSize: 11, color: AppColors.textSecondary, letterSpacing: 0.5)),
            const SizedBox(height: 14),
            _row(Icons.email_outlined, u.email),
            if ((u.phone ?? '').isNotEmpty) _row(Icons.phone_outlined, u.phone!),
            if ((u.storeName ?? '').isNotEmpty)
              _row(Icons.storefront_outlined, 'Store: ${u.storeName}'),
            _row(Icons.badge_outlined, 'CNIC: ${(u.cnic ?? '').isEmpty ? '— (not provided)' : u.cnic}'),
            if (u.verificationStatus == 'rejected' && (u.rejectionReason ?? '').isNotEmpty)
              _row(Icons.info_outline_rounded, 'Rejected: ${u.rejectionReason}'),
            const SizedBox(height: 16),
            Text(needsImages ? 'CNIC photos' : 'Verification',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 4),
            if (needsImages || u.hasCnicImages)
              const Text(
                  'Check that the name and number on the card match the details above.',
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            if (_loadingImgs)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (needsImages && !u.hasCnicImages)
              _warn('This rider did not upload both CNIC images.')
            else if (!needsImages && !u.hasCnicImages)
              const Text(
                  'Vendors register with their CNIC number (no photos). Check the number and store details above before approving.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
            else
              Row(children: [
                Expanded(child: _img('Front', _frontUrl)),
                const SizedBox(width: 10),
                Expanded(child: _img('Back', _backUrl)),
              ]),
            Obx(() {
              final err = Get.find<AdminController>().lastError.value;
              return err == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _warn(err),
                    );
            }),
            if (isPending || u.verificationStatus == 'rejected') ...[
              const SizedBox(height: 20),
              if (_rejecting) ...[
                TextField(
                  controller: _reason,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'Reason (shown to the rider), e.g. "CNIC photo is blurry"',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => setState(() => _rejecting = false),
                      child: const Text('Back'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error, foregroundColor: Colors.white),
                      onPressed: _busy ? null : () => _decide(false),
                      child: const Text('Confirm Reject'),
                    ),
                  ),
                ]),
              ] else
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                      onPressed: _busy ? null : () => setState(() => _rejecting = true),
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success, foregroundColor: Colors.white),
                      onPressed: (_busy || !canApprove) ? null : () => _decide(true),
                      child: _busy
                          ? const SizedBox(
                              width: 18, height: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Text('Verify & Approve'),
                    ),
                  ),
                ]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(IconData i, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Icon(i, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 13))),
        ]),
      );

  Widget _warn(String t) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 12))),
        ]),
      );

  Widget _img(String label, String? url) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: url == null ? null : () => _zoom(url),
            child: Container(
              height: 130,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.bgSection,
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: url == null
                  ? const Center(
                      child: Text('Unavailable', style: TextStyle(fontSize: 11)))
                  : Image.network(url, fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Center(
                          child: Text('Failed to load', style: TextStyle(fontSize: 11)))),
            ),
          ),
        ],
      );
}