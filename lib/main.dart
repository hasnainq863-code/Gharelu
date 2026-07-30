import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'core/di/service_locator.dart';

import 'app/app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await setupServiceLocator();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const ServlyApp());
}
