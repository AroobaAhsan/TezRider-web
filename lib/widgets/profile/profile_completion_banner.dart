import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../screens/account_verification_screen.dart';
import '../../services/verification_service.dart';
import '../../theme/app_theme.dart';

class ProfileCompletionBanner extends StatefulWidget {
  const ProfileCompletionBanner({super.key});

  static List<String> todo(VerificationInfo i) => [
        ...i.missing.map(VerificationService.labelFor),
        for (final d in i.documents)
          if (d.status == 'missing')
            '${d.label}: not submitted'
          else if (d.status == 'rejected')
            '${d.label}: rejected — upload again'
          else if (d.status == 'expired')
            '${d.label}: expired — upload the renewed one'
          else if (d.status == 'pending')
            '${d.label}: waiting for Admin verification',
        if (i.payoutStatus == 'pending') 'Payout account: waiting for Admin verification',
        if (i.payoutStatus == 'rejected') 'Payout account: rejected — please correct it',
      ];


  @override
  State<ProfileCompletionBanner> createState() => _ProfileCompletionBannerState();
}

class _ProfileCompletionBannerState extends State<ProfileCompletionBanner> {
  VerificationInfo? _info;
  StreamSubscription<List<Map<String, dynamic>>>? _live;
  Timer? _poll;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _stopWatching();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final info = await VerificationService.load();
      if (!mounted) return;
      setState(() => _info = info);
      if (info == null || info.ready) {
        _stopWatching();
      } else {
        _watch(info.userId);
      }
    } finally {
      _loading = false;
    }
  }

  /// While waiting for Admin: refresh the moment Admin acts (every review
  /// sends the user a notification), with a slow poll as a fallback when
  /// realtime is not enabled.
  void _watch(dynamic userId) {
    if (_live == null && userId != null) {
      try {
        _live = Supabase.instance.client
            .from('notifications')
            .stream(primaryKey: ['id'])
            .eq('user_id', userId)
            .order('created_at', ascending: false)
            .limit(1)
            .listen((_) => _load(), onError: (_) {});
      } catch (_) {}
    }
    _poll ??= Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  void _stopWatching() {
    _live?.cancel();
    _live = null;
    _poll?.cancel();
    _poll = null;
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    if (i == null || i.ready || !(i.role == 'rider' || i.role == 'vendor')) return const SizedBox.shrink();
    final items = ProfileCompletionBanner.todo(i);
    final onlyWaiting = i.missing.isEmpty && items.every((t) => t.contains('waiting for Admin'));
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: (onlyWaiting ? AppColors.warning : AppColors.error).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: (onlyWaiting ? AppColors.warning : AppColors.error).withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(onlyWaiting ? Icons.hourglass_top_rounded : Icons.assignment_late_rounded,
              color: onlyWaiting ? AppColors.warning : AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(onlyWaiting ? 'Verification in progress' : 'Complete Your Profile to Continue',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          onlyWaiting
              ? 'Your details are with Tez Rider for verification. You can ${i.role == 'rider' ? 'take deliveries' : 'receive orders'} once everything is approved.'
              : 'Your profile is incomplete. Please update your profile and submit all required information and documents. '
                  'You will be able to use your account features once your profile is completed and verified by Admin.',
          style: const TextStyle(fontSize: 12.5, height: 1.35),
        ),
        const SizedBox(height: 8),
        for (final t in items.take(6))
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('•  $t', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ),
        if (items.length > 6)
          Text('… and ${items.length - 6} more', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            onPressed: () async {
              await Get.to(() => const AccountVerificationScreen());
              _load();
            },
            icon: const Icon(Icons.edit_note_rounded, size: 18),
            label: Text('Update Profile'.tr),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
          ),
        ),
      ]),
    );
  }
}
