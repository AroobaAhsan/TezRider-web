import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthController extends GetxController {
  Future<void> logout({bool navigate = true}) async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    if (navigate) Get.offAllNamed('/login');
  }
}
