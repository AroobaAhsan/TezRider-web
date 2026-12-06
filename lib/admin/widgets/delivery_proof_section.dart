import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_theme.dart';
import '../controllers/admin_ops_controller.dart';
import 'admin_common.dart';
import '../../utils/value_parsing.dart';
import '../../widgets/image_zoom_dialog.dart';

/// Proof of delivery for dispute handling: live photo, time, GPS, distance from
/// the customer's address, OTP result, and (for exceptions) the admin decision.
/// Works for old orders too: they simply show "no proof recorded".
class DeliveryProofSection extends StatefulWidget {
  final String orderId;
  final String status;
  const DeliveryProofSection({super.key, required this.orderId, required this.status});

  @override
  State<DeliveryProofSection> createState() => _DeliveryProofSectionState();
}

class _DeliveryProofSectionState extends State<DeliveryProofSection> {
  static const double _farMeters = 200;
  late Future<Map<String, dynamic>> _future = _load();
  bool _busy = false;

  Future<Map<String, dynamic>> _load() async {
    final db = Supabase.instance.client;
    final id = int.parse(widget.orderId);
    final order = await db.from('orders').select().eq('id', id).maybeSingle();
    Map<String, dynamic>? proof;
    try {
      final rows = await db
          .from('delivery_proof')
          .select()
          .eq('order_id', id)
          .order('id', ascending: false)
          .limit(1);
      if (rows.isNotEmpty) proof = Map<String, dynamic>.from(rows.first);
    } catch (_) {/* table may not exist on older setups */}
    return {'order': order, 'proof': proof};
  }

  double _distance(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(a.toDouble()));
  }

  Future<void> _resolve(String decision) async {
    final complete = decision == 'complete';
    final notes = await askReason(
      title: complete ? 'Mark order delivered' : 'Send rider back',
      message: complete
          ? 'Closes the order WITHOUT an OTP check. Write why you accept the rider\'s exception.'
          : 'Reopens the order and sends the customer a new OTP.',
      confirmLabel: complete ? 'Mark delivered' : 'Send back',
      color: complete ? AppColors.success : AppColors.warning,
    );
    if (notes == null) return;
    setState(() => _busy = true);
    final ops = Get.find<AdminOpsController>();
    final err = await ops.resolveDeliveryException(widget.orderId, decision, notes);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _future = _load();
    });
    err == null ? adminSnack('Exception resolved') : adminSnack(err, error: true);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (_, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        if (snap.hasError || snap.data == null) return const SizedBox.shrink();
        final order = snap.data!['order'] as Map<String, dynamic>?;
        final proof = snap.data!['proof'] as Map<String, dynamic>?;
        if (order == null) return const SizedBox.shrink();

        final url = (proof?['image_url'] ?? order['delivery_proof_url'])?.toString() ?? '';
        final isException = widget.status == 'delivery_exception';
        final isDelivered = widget.status == 'delivered';
        if (url.isEmpty && !isException && !isDelivered) return const SizedBox.shrink();

        final lat = asDoubleOrNull(proof?['latitude'] ?? order['delivery_proof_lat']);
        final lng = asDoubleOrNull(proof?['longitude'] ?? order['delivery_proof_lng']);
        final acc = asDoubleOrNull(proof?['accuracy'] ?? order['delivery_proof_accuracy']);
        final aLat = asDoubleOrNull(order['delivery_lat']);
        final aLng = asDoubleOrNull(order['delivery_lng']);
        double? dist = asDoubleOrNull(order['delivery_distance_m']);
        if (dist == null && lat != null && lng != null && aLat != null && aLng != null) {
          dist = _distance(lat, lng, aLat, aLng);
        }
        final far = order['delivery_far_from_address'] == true || (dist != null && dist > _farMeters);
        final mocked = order['delivery_is_mocked'] == true || proof?['is_mocked'] == true;
        final otpAt = asLocalDateTime(order['otp_verified_at']);
        final captured = asLocalDateTime(proof?['captured_at'] ?? order['delivery_proof_timestamp']);
        final received = asLocalDateTime(proof?['server_received_at'] ?? proof?['verified_at']);
        final reason = (order['delivery_exception_reason'] ?? proof?['exception_reason'])?.toString() ?? '';

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: adminCardDeco(border: (far || mocked || isException) ? AppColors.warning : null),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.verified_user_outlined, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              const Text('Proof of delivery', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              const Spacer(),
              if (isException) adminPill('EXCEPTION', AppColors.warning),
              if (far) ...[const SizedBox(width: 6), adminPill('FAR FROM ADDRESS', AppColors.error)],
              if (mocked) ...[const SizedBox(width: 6), adminPill('MOCK GPS', AppColors.error)],
            ]),
            const SizedBox(height: 10),
            if (url.isEmpty)
              const Text(
                'No proof recorded for this order (delivered before proof-of-delivery was introduced).',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
            else
              _ProofPhoto(url: url),
            const SizedBox(height: 8),
            adminInfoRow('Photo taken', adminDate(captured)),
            adminInfoRow('Server time', adminDate(received)),
            adminInfoRow('GPS', lat == null || lng == null
                ? '—'
                : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}${acc == null ? '' : '  (±${acc.toStringAsFixed(0)} m)'}'),
            adminInfoRow('From address', dist == null
                ? '—'
                : '${dist.round()} m${far ? '  (over ${_farMeters.round()} m)' : ''}'),
            adminInfoRow('OTP verified', otpAt != null ? 'Yes · ${adminDate(otpAt)}' : (isException ? 'No (rider reported an exception)' : 'No')),
            if (reason.isNotEmpty) adminInfoRow('Exception', reason),
            if (isException) ...[
              const SizedBox(height: 10),
              if (_busy)
                const Center(child: CircularProgressIndicator(strokeWidth: 2))
              else
                Wrap(spacing: 10, runSpacing: 10, children: [
                  adminActionButton('Mark delivered', AppColors.success, () => _resolve('complete'),
                      icon: Icons.check_circle_outline_rounded),
                  adminActionButton('Send rider back', AppColors.warning, () => _resolve('redeliver'),
                      icon: Icons.replay_rounded),
                ]),
            ],
          ]),
        );
      },
    );
  }
}

/// Shows the proof photo. Tries a short-lived signed URL first (works when the bucket is
/// private) and falls back to the stored https URL. Never renders non-https links.
class _ProofPhoto extends StatelessWidget {
  final String url;
  const _ProofPhoto({required this.url});

  Future<String?> _resolve() async {
    final u = Uri.tryParse(url);
    if (u == null || u.scheme != 'https') return null;
    final m = RegExp(r'/storage/v1/object/(?:public|sign|authenticated)/([^/]+)/([^?]+)').firstMatch(u.path);
    if (m != null) {
      try {
        return await Supabase.instance.client.storage
            .from(Uri.decodeComponent(m.group(1)!))
            .createSignedUrl(Uri.decodeComponent(m.group(2)!), 600);
      } catch (_) {/* bucket may be public: use the stored URL */}
    }
    return url;
  }

  void _zoom(String shown) => showImageZoomDialog(shown);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _resolve(),
      builder: (_, s) {
        if (s.connectionState != ConnectionState.done) {
          return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
        }
        final shown = s.data;
        if (shown == null) {
          return const Text('Proof link is not a valid https URL',
              style: TextStyle(fontSize: 12, color: AppColors.error));
        }
        return GestureDetector(
          onTap: () => _zoom(shown),
          child: Container(
            height: 190,
            width: double.infinity,
            decoration: BoxDecoration(color: AppColors.bgSection, borderRadius: BorderRadius.circular(12)),
            clipBehavior: Clip.antiAlias,
            child: Image.network(shown, fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(
                    child: Text('Photo could not be loaded', style: TextStyle(fontSize: 12)))),
          ),
        );
      },
    );
  }
}