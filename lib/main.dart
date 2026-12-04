import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/adjust_tracker.dart';
import 'core/analytics.dart';
import 'core/controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase (Auth). Uses ios/Runner/GoogleService-Info.plist. The app still
  // runs (local account fallback) if Firebase cannot start.
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  AdjustTracker.init();
  await AppAnalytics.instance.init();
  final controller = AppController();
  await controller.bootstrap();
  runApp(CleanerApp(controller: controller));
}
