import 'package:flutter_test/flutter_test.dart';
import 'package:tezrider_portal/services/financial_service.dart';
import 'package:tezrider_portal/admin/models/admin_models.dart';
import 'package:tezrider_portal/controllers/vendor_controller.dart';
import 'package:tezrider_portal/web/web_login_screen.dart';

void main() {
  group('FeeConfig validation and parsing', () {
    test('defaults to 10% company, 90% rider, 2% submission fee', () {
      const cfg = FeeConfig();
      expect(cfg.companyCommissionPercent, 10.0);
      expect(cfg.riderSharePercent, 90.0);
      expect(cfg.submissionFeeMode, 'percentage');
      expect(cfg.submissionFeeValue, 2.0);
    });

    test('clamps percentages and keeps rider share = 100 - company share', () {
      final cfg = FeeConfig.fromJson({
        'company_commission_percent': '15',
        'rider_share_percent': '50',
        'submission_fee_mode': 'FIXED',
        'submission_fee_value': '35',
      });
      expect(cfg.companyCommissionPercent, 15.0);
      expect(cfg.riderSharePercent, 85.0);
      expect(cfg.submissionFeeMode, 'fixed');
      expect(cfg.submissionFeeValue, 35.0);

      final clamped = FeeConfig.fromJson({
        'company_commission_percent': '150',
        'submission_fee_mode': 'unknown',
        'submission_fee_value': '-10',
      });
      expect(clamped.companyCommissionPercent, 100.0);
      expect(clamped.riderSharePercent, 0.0);
      expect(clamped.submissionFeeMode, 'percentage');
      expect(clamped.submissionFeeValue, 0.0);
    });
  });

  group('Submission / service fee calculation', () {
    test('calculates percentage submission fee accurately', () {
      const cfg = FeeConfig(submissionFeeMode: 'percentage', submissionFeeValue: 2.0);
      expect(FinancialService.computeSubmissionFee(1000, cfg), 20.0);
      expect(FinancialService.computeSubmissionFee(450, cfg), 9.0);
      expect(FinancialService.computeSubmissionFee(0, cfg), 0.0);
    });

    test('calculates fixed submission fee accurately', () {
      const cfg = FeeConfig(submissionFeeMode: 'fixed', submissionFeeValue: 25.0);
      expect(FinancialService.computeSubmissionFee(1000, cfg), 25.0);
      expect(FinancialService.computeSubmissionFee(200, cfg), 25.0);
      expect(FinancialService.computeSubmissionFee(0, cfg), 0.0);
    });
  });

  group('Automatic inDrive-style commission calculation & edge cases', () {
    test('Rs. 200 delivered order yields Rs. 20 company (10%) and Rs. 180 rider (90%)', () {
      const cfg = FeeConfig(companyCommissionPercent: 10.0, riderSharePercent: 90.0);
      final b = FinancialService.computeCommissionBreakdown(
        deliveryAmount: 200,
        orderStatus: 'delivered',
        paymentStatus: 'paid',
        config: cfg,
      );
      expect(b.isEligible, true);
      expect(b.commissionStatus, 'calculated');
      expect(b.companyCommission, 20.0);
      expect(b.riderEarning, 180.0);
    });

    test('supports custom admin-configured commission split (15% / 85%)', () {
      const cfg = FeeConfig(companyCommissionPercent: 15.0, riderSharePercent: 85.0);
      final b = FinancialService.computeCommissionBreakdown(
        deliveryAmount: 200,
        orderStatus: 'delivered',
        paymentStatus: 'pending',
        config: cfg,
      );
      expect(b.isEligible, true);
      expect(b.companyCommission, 30.0);
      expect(b.riderEarning, 170.0);
    });

    test('cancelled, refunded, and failed-payment orders yield zero commission & zero rider share', () {
      const cfg = FeeConfig(companyCommissionPercent: 10.0, riderSharePercent: 90.0);

      final cancelled = FinancialService.computeCommissionBreakdown(
        deliveryAmount: 200,
        orderStatus: 'cancelled',
        config: cfg,
      );
      expect(cancelled.isEligible, false);
      expect(cancelled.commissionStatus, 'voided');
      expect(cancelled.companyCommission, 0.0);
      expect(cancelled.riderEarning, 0.0);

      final refunded = FinancialService.computeCommissionBreakdown(
        deliveryAmount: 200,
        orderStatus: 'delivered',
        paymentStatus: 'refunded',
        config: cfg,
      );
      expect(refunded.isEligible, false);
      expect(refunded.commissionStatus, 'refunded');
      expect(refunded.companyCommission, 0.0);
      expect(refunded.riderEarning, 0.0);

      final failed = FinancialService.computeCommissionBreakdown(
        deliveryAmount: 200,
        orderStatus: 'delivered',
        paymentStatus: 'failed',
        config: cfg,
      );
      expect(failed.isEligible, false);
      expect(failed.commissionStatus, 'failed');
      expect(failed.companyCommission, 0.0);
      expect(failed.riderEarning, 0.0);

      final inProgress = FinancialService.computeCommissionBreakdown(
        deliveryAmount: 200,
        orderStatus: 'on_the_way',
        config: cfg,
      );
      expect(inProgress.isEligible, false);
      expect(inProgress.commissionStatus, 'pending');
      expect(inProgress.companyCommission, 0.0);
      expect(inProgress.riderEarning, 0.0);
    });

    test('AdminOrder.resolvedCommission respects saved values and voids cancelled orders', () {
      final delivered = AdminOrder.fromJson({
        'id': 1,
        'amount': 1220,
        'fare': 200,
        'submission_fee': 20,
        'order_status': 'delivered',
        'payment_status': 'paid',
        'commission_status': 'calculated',
        'company_commission': 20,
        'rider_earning': 180,
        'created_at': '2026-11-28T00:00:00Z',
      });
      final b1 = delivered.resolvedCommission(const FeeConfig());
      expect(b1.companyCommission, 20.0);
      expect(b1.riderEarning, 180.0);

      final voided = AdminOrder.fromJson({
        'id': 2,
        'amount': 500,
        'fare': 200,
        'order_status': 'cancelled',
        'company_commission': 20,
        'rider_earning': 180,
        'created_at': '2026-11-28T00:00:00Z',
      });
      final b2 = voided.resolvedCommission(const FeeConfig());
      expect(b2.isEligible, false);
      expect(b2.companyCommission, 0.0);
      expect(b2.riderEarning, 0.0);
    });
  });

  group('Public LandingStats real DB formatting', () {
    test('uses engaging figure-free labels when order metrics are empty', () {
      final empty = LandingStats.fromJson({});
      expect(empty.deliveriesDisplay, 'Express');
      expect(empty.deliveriesLabel, 'Doorstep Delivery');
      expect(empty.fulfillmentDisplay, 'Verified');
      expect(empty.avgTimeDisplay, 'Live ETA');
      expect(empty.avgTimeLabel, 'Estimated Delivery Time');
      expect(empty.partnerStoresDisplay, 'Active Network');
    });

    test('formats real Supabase aggregate counts accurately', () {
      final live = LandingStats.fromJson({
        'monthly_deliveries': 42,
        'delivered_count': 39,
        'fulfillment_rate': 92.9,
        'avg_delivery_minutes': 24,
        'partner_stores': 29,
        'food_stores': 7,
        'active_riders': 5,
      });
      expect(live.deliveriesDisplay, '42');
      expect(live.fulfillmentDisplay, '92.9%');
      expect(live.avgTimeDisplay, '24 min');
      expect(live.partnerStoresDisplay, '29');
      expect(live.foodStores, 7);
    });
  });

  group('Vendor order status sync & sequential workflow guards', () {
    test('resolveEffectiveStatus follows the app workflow (rider stages come from the order)', () {
      expect(
        VendorController.resolveEffectiveStatus({
          'status': 'on_the_way',
          'orders': {'order_status': 'delivered'},
        }),
        'delivered',
      );
      // Preparing is its own step now (same as the app).
      expect(
        VendorController.resolveEffectiveStatus({
          'status': 'preparing',
          'orders': {'order_status': 'accepted'},
        }),
        'preparing',
      );
      // Rider stages written on the order win over the store's own part.
      expect(
        VendorController.resolveEffectiveStatus({
          'status': 'ready_for_pickup',
          'orders': {'order_status': 'rider_assigned'},
        }),
        'rider_assigned',
      );
      // This store is ready, other stores in the order are not.
      expect(
        VendorController.resolveEffectiveStatus({
          'status': 'ready_for_pickup',
          'orders': {'order_status': 'preparing'},
        }),
        'ready',
      );
      expect(
        VendorController.resolveEffectiveStatus({
          'status': 'rejected',
          'orders': {'order_status': 'rejected'},
        }),
        'rejected',
      );
      expect(
        VendorController.resolveEffectiveStatus({'status': 'pending_prescription', 'orders': {'order_status': 'pending'}}),
        'pending_prescription',
      );
    });

    test('canTransitionVendorOrder enforces previous step completion before advancing', () {
      expect(VendorController.canTransitionVendorOrder('pending', 'accepted'), true);
      expect(VendorController.canTransitionVendorOrder('pending', 'rejected'), true);
      expect(VendorController.canTransitionVendorOrder('pending', 'ready'), false);
      expect(VendorController.canTransitionVendorOrder('pending', 'delivered'), false);
      expect(VendorController.canTransitionVendorOrder('accepted', 'preparing'), true);
      expect(VendorController.canTransitionVendorOrder('accepted', 'ready'), true);
      expect(VendorController.canTransitionVendorOrder('preparing', 'ready'), true);
      // Delivery is completed by the rider after the customer's OTP, never by the store.
      expect(VendorController.canTransitionVendorOrder('on_the_way', 'delivered'), false);
      expect(VendorController.canTransitionVendorOrder('delivered', 'pending'), false);
    });
  });

  group('Vendor web signup validation parity', () {
    test('validates and formats 13-digit CNIC matching mobile app', () {
      expect(VendorSignupValidator.isValidCnic('37400-1234567-9'), true);
      expect(VendorSignupValidator.isValidCnic('3740012345679'), true);
      expect(VendorSignupValidator.isValidCnic('37400-12345-9'), false);
      expect(VendorSignupValidator.formatCnic('3740012345679'), '37400-1234567-9');
    });

    test('validates vendor email format', () {
      expect(VendorSignupValidator.isValidEmail('store@tezrider.com'), true);
      expect(VendorSignupValidator.isValidEmail('invalid-email'), false);
    });
  });
}
