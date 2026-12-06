// Smoke test for the portal's route table.
// (Replaces the default Flutter counter template, which referenced a `MyApp`
// class that does not exist in this project and failed to compile.)

import 'package:flutter_test/flutter_test.dart';
import 'package:tezrider_portal/middleware/auth_middleware.dart';
import 'package:tezrider_portal/routes/app_routes.dart';

void main() {
  test('portal exposes landing, login, admin and vendor routes', () {
    final names = AppRoutes.pages.map((p) => p.name).toList();
    expect(names, containsAll(['/', '/login', '/admin_home', '/vendor_home']));
  });

  test('admin and vendor dashboards stay behind the auth middleware', () {
    for (final name in [AppRoutes.adminHome, AppRoutes.vendorHome]) {
      final page = AppRoutes.pages.firstWhere((p) => p.name == name);
      expect((page.middlewares ?? const []).whereType<AuthMiddleware>(), isNotEmpty, reason: name);
    }
  });
}
