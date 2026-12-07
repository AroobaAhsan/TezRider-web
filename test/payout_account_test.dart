import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:tezrider_portal/admin/widgets/payout_account_box.dart';
import 'package:tezrider_portal/services/payout_account_service.dart';

void main() {
  test('payout account maps wallet method and status', () {
    final a = PayoutAccount.fromJson({
      'vendor_user_id': 224,
      'method': 'jazzcash',
      'account_title': 'Ayesha Nadeem',
      'account_number': '03001234567',
      'verification_status': 'verified',
    }, 'vendor_user_id');
    expect(a.userId, '224');
    expect(a.methodLabel, 'JazzCash');
    expect(a.payoutMethodOption, 'JazzCash');
    expect(a.isVerified, isTrue);

    final b = PayoutAccount.fromJson({'rider_user_id': 9, 'method': 'easypaisa', 'account_number': '0345'}, 'rider_user_id');
    expect(b.methodLabel, 'Easypaisa');
    expect(b.status, 'pending');
  });

  testWidgets('box shows the number and verify button, and a warning when missing', (t) async {
    const acc = PayoutAccount(
      userId: '1',
      method: 'easypaisa',
      title: 'Ali Raza',
      number: '03451234567',
    );
    await t.pumpWidget(GetMaterialApp(
      home: Scaffold(
        body: Column(children: [
          PayoutAccountBox(account: acc, onVerify: () {}, onReject: () {}),
          const PayoutAccountBox(account: null),
        ]),
      ),
    ));
    expect(find.text('03451234567'), findsOneWidget);
    expect(find.text('Easypaisa'), findsOneWidget);
    expect(find.text('Verify account'), findsOneWidget);
    expect(find.textContaining('No payout account added yet'), findsOneWidget);
  });
}
