import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../theme/app_theme.dart';
import '../../widgets/engaging_ui.dart';

BoxDecoration adminCardDeco({Color? border}) => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: border == null ? AppColors.cardBorder : border.withValues(alpha: 0.30),
      ),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryDark.withValues(alpha: 0.04),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
    );

Widget adminPill(String text, Color color) => StatusPillBadge(label: text, color: color);

Color accountStatusColor(String s) =>
    s == 'blocked' ? AppColors.error : s == 'suspended' ? AppColors.warning : AppColors.success;

Color orderStatusColor(String s) {
  switch (s) {
    case 'delivered':
      return AppColors.success;
    case 'cancelled':
      return AppColors.error;
    case 'on_the_way':
      return AppColors.info;
    default:
      return AppColors.warning;
  }
}

void adminSnack(String msg, {bool error = false}) => Get.snackbar(
      error ? 'Error' : 'Done',
      msg,
      backgroundColor: error ? AppColors.error : AppColors.success,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      borderRadius: 14,
      duration: Duration(seconds: error ? 5 : 3),
    );

String adminDate(DateTime? d) {
  if (d == null) return '—';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h24 = d.hour;
  final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
  final ampm = h24 >= 12 ? 'PM' : 'AM';
  final min = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${months[d.month - 1]} ${d.year} · $h12:$min $ampm';
}

/// Asks for a mandatory reason. Returns the trimmed text or null if cancelled.
Future<String?> askReason({
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  Color color = AppColors.primary,
}) {
  return Get.dialog<String>(_ReasonDialog(
      title: title, message: message, confirmLabel: confirmLabel, color: color));
}

class _ReasonDialog extends StatefulWidget {
  final String title, message, confirmLabel;
  final Color color;
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.color,
  });
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            maxLines: 3,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: 'Reason (required)'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.color,
            foregroundColor: Colors.white,
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          onPressed: _c.text.trim().isEmpty ? null : () => Get.back(result: _c.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Rounded white sheet container used by the admin bottom sheets.
class AdminSheet extends StatelessWidget {
  final List<Widget> children;
  const AdminSheet({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, sc) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

Widget adminInfoRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

Widget adminActionButton(String label, Color color, VoidCallback onTap, {IconData? icon}) =>
    SizedBox(
      height: 42,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon ?? Icons.bolt_rounded, size: 16, color: color),
        label: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withValues(alpha: 0.11),
          elevation: 0,
          minimumSize: Size.zero,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );

Widget adminFilterChips<T>({
  required List<T> values,
  required T selected,
  required String Function(T) label,
  required ValueChanged<T> onTap,
}) =>
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: values.map((v) {
          final sel = v == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                label(v),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: sel ? Colors.white : AppColors.textSecondary,
                ),
              ),
              selected: sel,
              selectedColor: AppColors.primaryDark,
              backgroundColor: Colors.white,
              onSelected: (_) => onTap(v),
            ),
          );
        }).toList(),
      ),
    );

Widget adminHistoryList(List<dynamic> entries) {
  if (entries.isEmpty) {
    return const Text('No history yet.', style: TextStyle(color: AppColors.textHint, fontSize: 12));
  }
  return Column(
    children: entries.map<Widget>((e) {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.bgLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${e.action.toString().replaceAll('_', ' ')}  ·  ${e.oldValue ?? '—'} → ${e.newValue ?? '—'}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
            if ((e.reason ?? '').toString().isNotEmpty)
              Text('Reason: ${e.reason}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            Text(
              '${e.adminEmail ?? 'admin'} · ${adminDate(e.createdAt)}',
              style: const TextStyle(fontSize: 10, color: AppColors.textHint),
            ),
          ],
        ),
      );
    }).toList(),
  );
}
