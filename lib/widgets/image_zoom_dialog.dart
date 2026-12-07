import 'package:flutter/material.dart';
import 'package:get/get.dart';

void showImageZoomDialog(String url) => Get.dialog(Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(8),
      child: InteractiveViewer(minScale: 1, maxScale: 5, child: Image.network(url, fit: BoxFit.contain)),
    ));
