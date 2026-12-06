import 'package:flutter_test/flutter_test.dart';
import 'package:tezrider_portal/services/vendor_finance_service.dart';
import 'package:tezrider_portal/widgets/vendor_finance_widgets.dart';

void main() {
  group('Vendor commission calculation (mirrors tz_sync_vendor_ledger)', () {
    test('Rs. 1,000 at 10% -> platform Rs. 100, vendor Rs. 900', () {
      final s = computeVendorCommission(1000, 10);
      expect(s.gross, 1000);
      expect(s.commission, 100);
      expect(s.net, 900);
    });

    test('rate is configurable, not hard-coded', () {
      expect(computeVendorCommission(1000, 12.5).commission, 125);
      expect(computeVendorCommission(1000, 0).net, 1000);
      expect(computeVendorCommission(1000, 100).net, 0);
    });

    test('rounds to paisa and commission + net always equals gross', () {
      for (final g in <double>[333.33, 99.99, 1234.567, 0.01, 7]) {
        for (final r in [7.5, 10.0, 12.35, 33.33]) {
          final s = computeVendorCommission(g, r);
          expect(((s.commission + s.net) * 100).round(), (s.gross * 100).round(),
              reason: 'gross $g rate $r');
          expect(s.commission >= 0 && s.net >= 0, isTrue);
        }
      }
      expect(computeVendorCommission(333.33, 7.5).commission, 25.0);
    });

    test('out-of-range inputs are clamped safely', () {
      expect(computeVendorCommission(-50, 10).gross, 0);
      expect(computeVendorCommission(100, 150).commission, 100);
      expect(computeVendorCommission(100, -5).commission, 0);
    });
  });

  group('Earnings eligibility (cancelled / refunded / failed never earn)', () {
    bool elig(String os, String ps, String vs, [double amt = 500]) => isVendorOrderEligibleForEarnings(
        orderStatus: os, paymentStatus: ps, vendorOrderStatus: vs, subTotal: amt);

    test('delivered & paid counts', () {
      expect(elig('delivered', 'paid', 'delivered'), isTrue);
      expect(elig('Delivered', 'PAID', 'on_the_way'), isTrue);
    });
    test('undelivered orders do not count', () {
      for (final os in ['placed', 'accepted', 'on_the_way', 'pending']) {
        expect(elig(os, 'pending', 'accepted'), isFalse, reason: os);
      }
    });
    test('cancelled, refunded and failed orders do not count', () {
      expect(elig('cancelled', 'pending', 'cancelled'), isFalse);
      expect(elig('refunded', 'refunded', 'delivered'), isFalse);
      expect(elig('delivered', 'refunded', 'delivered'), isFalse);
      expect(elig('delivered', 'failed', 'delivered'), isFalse);
      expect(elig('payment_failed', 'failed', 'delivered'), isFalse);
      expect(elig('delivered', 'paid', 'prescription_rejected'), isFalse);
      expect(elig('delivered', 'paid', 'cancelled'), isFalse);
    });
    test('zero-amount vendor orders do not count', () {
      expect(elig('delivered', 'paid', 'delivered', 0), isFalse);
    });
  });

  group('Payout status workflow', () {
    test('allowed transitions', () {
      expect(canTransitionPayout('pending', 'processing'), isTrue);
      expect(canTransitionPayout('pending', 'completed'), isTrue);
      expect(canTransitionPayout('processing', 'completed'), isTrue);
      expect(canTransitionPayout('processing', 'failed'), isTrue);
      expect(canTransitionPayout('pending', 'cancelled'), isTrue);
    });
    test('completed / failed / cancelled are final (no double processing)', () {
      for (final from in ['completed', 'failed', 'cancelled']) {
        for (final to in ['pending', 'processing', 'completed', 'failed', 'cancelled']) {
          expect(canTransitionPayout(from, to), isFalse, reason: '$from -> $to');
        }
      }
      expect(canTransitionPayout('processing', 'pending'), isFalse);
    });
  });

  group('Ledger settlement state', () {
    VendorLedgerEntry e({String status = 'earned', String? payoutId, String? payoutStatus}) =>
        VendorLedgerEntry.fromJson({
          'id': 1,
          'vendor_order_id': 2,
          'order_id': 3,
          'vendor_user_id': 4,
          'gross_amount': 1000,
          'commission_rate': 10,
          'commission_amount': 100,
          'net_amount': 900,
          'status': status,
          'payout_id': payoutId,
        })..payoutStatus = payoutStatus;

    test('maps to unpaid / in process / paid / reversed', () {
      expect(e().settlement, 'unpaid');
      expect(e(payoutId: '9', payoutStatus: 'pending').settlement, 'in_process');
      expect(e(payoutId: '9', payoutStatus: 'processing').settlement, 'in_process');
      expect(e(payoutId: '9', payoutStatus: 'completed').settlement, 'paid');
      expect(e(status: 'reversed').settlement, 'reversed');
      expect(e(status: 'reversed', payoutId: '9', payoutStatus: 'completed').settlement, 'reversed_after_paid');
    });

    test('parses server numbers given as strings', () {
      final x = VendorLedgerEntry.fromJson({
        'id': '7', 'vendor_order_id': '8', 'order_id': '9', 'vendor_user_id': '10',
        'gross_amount': '250.50', 'commission_rate': '10', 'commission_amount': '25.05', 'net_amount': '225.45',
      });
      expect(x.gross, 250.5);
      expect(x.net, 225.45);
      expect(x.status, 'earned');
    });
  });

  group('Summaries', () {
    test('admin totals add up across vendors', () {
      final fin = AdminVendorFinance(10, [
        VendorFinanceRow.fromJson({'vendor_user_id': 1, 'gross': 1000, 'commission': 100, 'net': 900, 'unpaid': 900, 'orders': 1}),
        VendorFinanceRow.fromJson({'vendor_user_id': 2, 'gross': '500', 'commission': '50', 'net': '450', 'paid': '450', 'orders': 2}),
      ]);
      final t = fin.totals;
      expect(t.gross, 1500);
      expect(t.commission, 150);
      expect(t.net, 1350);
      expect(t.unpaid, 900);
      expect(t.paid, 450);
      expect(t.orders, 3);
    });

    test('vendor summary parses rate source', () {
      final m = MyVendorFinance.fromJson({'commission_rate': 8, 'rate_source': 'vendor_override', 'net': 920});
      expect(m.hasOverride, isTrue);
      expect(m.commissionRate, 8);
      expect(m.totals.net, 920);
    });
  });

  group('Money formatting', () {
    test('formats rupees with grouping and paisa', () {
      expect(fmtRs(0), 'Rs. 0');
      expect(fmtRs(900), 'Rs. 900');
      expect(fmtRs(1234567.5), 'Rs. 1,234,567.50');
      expect(fmtRs(1.999), 'Rs. 2');
      expect(fmtRs(-25.05), '-Rs. 25.05');
      expect(fmtPct(10), '10%');
      expect(fmtPct(12.5), '12.50%');
    });
  });
}
