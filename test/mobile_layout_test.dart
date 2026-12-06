// ignore_for_file: depend_on_referenced_packages, deprecated_member_use
// Landing + login pages must fit phone screens without overflow.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tezrider_portal/web/web_landing_screen.dart';
import 'package:tezrider_portal/web/web_login_screen.dart';

Future<List<String>> probe(WidgetTester tester, Widget w, Size size) async {
  final errors = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    final s = d.toString();
    final loc = RegExp(r'(web_landing_screen|landing_widgets|web_login_screen)\.dart:\d+')
        .allMatches(s)
        .map((m) => m.group(0))
        .toSet()
        .join(',');
    errors.add('${d.exceptionAsString().split('\n').first} @ $loc');
  };
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  await tester.pumpWidget(GetMaterialApp(home: w));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  // scroll through the page to build every section
  for (var i = 0; i < 12; i++) {
    final s = find.byType(Scrollable);
    if (s.evaluate().isEmpty) break;
    await tester.drag(s.first, const Offset(0, -500), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 200));
  }
  FlutterError.onError = old;
  tester.view.reset();
  return errors;
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'https://example.supabase.co', anonKey: 'x');
  });

  for (final size in const [Size(360, 740), Size(390, 844)]) {
    testWidgets('landing ${size.width}', (t) async {
      final e = await probe(t, const WebLandingScreen(), size);
      expect(e.where((x) => x.contains('overflowed')).toList(), isEmpty);
    });
    testWidgets('login ${size.width}', (t) async {
      final e = await probe(t, const WebLoginScreen(), size);
      expect(e.where((x) => x.contains('overflowed')).toList(), isEmpty);
    });
  }
}
