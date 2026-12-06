import 'package:get/get.dart';
import '../controllers/prescription_controller.dart';
import '../middleware/auth_middleware.dart';
import '../screens/admin_dashboard.dart';
import '../widgets/role_gate.dart';
import '../screens/vendor_dashboard.dart';
import '../web/web_landing_screen.dart';
import '../web/web_login_screen.dart';

class AppRoutes {
  static const landing = '/';
  static const login = '/login';
  static const adminHome = '/admin_home';
  static const vendorHome = '/vendor_home';

  static final pages = [
    GetPage(name: landing, page: () => const WebLandingScreen()),
    GetPage(name: login, page: () => const WebLoginScreen()),
    GetPage(
      name: adminHome,
      page: () => const RoleGate(role: 'admin', child: AdminDashboard()),
      middlewares: [AuthMiddleware()],
    ),
    GetPage(
      name: vendorHome,
      page: () {
        // The prescription review screen expects this controller to exist.
        if (!Get.isRegistered<PrescriptionController>()) {
          Get.put(PrescriptionController());
        }
        return const RoleGate(role: 'vendor', child: VendorDashboard());
      },
      middlewares: [AuthMiddleware()],
    ),
  ];
}