import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../services/financial_service.dart';
import '../../theme/app_theme.dart';
import '../controllers/admin_ops_controller.dart';

/// Dialog to edit the company / rider commission split and the customer
/// submission (service) fee, with a live calculation preview.
Future<void> showCommissionSettingsDialog(AdminOpsController opsCtrl) async {
  final current = opsCtrl.feeConfig.value;
  final compCtrl = TextEditingController(text: current.companyCommissionPercent.toStringAsFixed(1));
  final riderCtrl = TextEditingController(text: current.riderSharePercent.toStringAsFixed(1));
  final feeCtrl = TextEditingController(text: current.submissionFeeValue.toStringAsFixed(current.submissionFeeMode == 'fixed' ? 0 : 1));
  String feeMode = current.submissionFeeMode;
  String? errMsg;

  await Get.dialog(
    StatefulBuilder(
      builder: (ctx, setD) {
        final comp = double.tryParse(compCtrl.text.trim()) ?? current.companyCommissionPercent;
        final rider = double.tryParse(riderCtrl.text.trim()) ?? (100 - comp);
        final feeVal = double.tryParse(feeCtrl.text.trim()) ?? current.submissionFeeValue;
        final previewCfg = FeeConfig(
          companyCommissionPercent: comp.clamp(0, 100),
          riderSharePercent: rider.clamp(0, 100),
          submissionFeeMode: feeMode,
          submissionFeeValue: feeVal.clamp(0, 100000),
        );
        final split200 = FinancialService.computeCommissionBreakdown(
          deliveryAmount: 200,
          orderStatus: 'delivered',
          paymentStatus: 'paid',
          config: previewCfg,
        );
        final sub1000 = FinancialService.computeSubmissionFee(1000, previewCfg);

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('Commission & Service Fee Config', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: compCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Company Commission (%)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) {
                            final c = double.tryParse(v);
                            if (c != null && c >= 0 && c <= 100) {
                              riderCtrl.text = (100 - c).toStringAsFixed(1);
                            }
                            setD(() => errMsg = null);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: riderCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Rider Share (%)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) {
                            final r = double.tryParse(v);
                            if (r != null && r >= 0 && r <= 100) {
                              compCtrl.text = (100 - r).toStringAsFixed(1);
                            }
                            setD(() => errMsg = null);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: feeMode,
                    decoration: const InputDecoration(
                      labelText: 'Submission / Service Fee Type',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'percentage', child: Text('Percentage (%) of Order Subtotal')),
                      DropdownMenuItem(value: 'fixed', child: Text('Fixed Amount (PKR) per Order')),
                    ],
                    onChanged: (v) {
                      if (v != null) setD(() => feeMode = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: feeCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: feeMode == 'fixed' ? 'Submission Fee (PKR)' : 'Submission Fee (%)',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setD(() => errMsg = null),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Live Calculation Preview', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          '• Rs. 200 delivery → Company: Rs. ${split200.companyCommission.toStringAsFixed(2)} · Rider: Rs. ${split200.riderEarning.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          '• Rs. 1,000 order → Customer Submission Fee: Rs. ${sub1000.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (errMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(errMsg!, style: const TextStyle(color: AppColors.error, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
            Obx(() => ElevatedButton(
                  onPressed: opsCtrl.savingFees.value
                      ? null
                      : () async {
                          final c = double.tryParse(compCtrl.text.trim());
                          final r = double.tryParse(riderCtrl.text.trim());
                          final fv = double.tryParse(feeCtrl.text.trim());
                          if (c == null || r == null || fv == null) {
                            setD(() => errMsg = 'Enter valid numeric values.');
                            return;
                          }
                          final next = FeeConfig(
                            companyCommissionPercent: c,
                            riderSharePercent: r,
                            submissionFeeMode: feeMode,
                            submissionFeeValue: fv,
                          );
                          final err = await opsCtrl.updateFeeConfig(next);
                          if (err != null) {
                            setD(() => errMsg = err);
                            return;
                          }
                          Get.back();
                          Get.snackbar(
                            'Saved',
                            'Commission (${next.companyCommissionPercent.toStringAsFixed(0)}% / ${next.riderSharePercent.toStringAsFixed(0)}%) & Submission Fee (${next.submissionFeeLabel}) updated.',
                            backgroundColor: AppColors.success,
                            colorText: Colors.white,
                            snackPosition: SnackPosition.BOTTOM,
                          );
                        },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                  child: opsCtrl.savingFees.value
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Save Settings'),
                )),
          ],
        );
      },
    ),
  );
}
