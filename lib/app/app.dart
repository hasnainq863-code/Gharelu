import 'package:flutter/material.dart';

import '../core/design_system/theme/app_theme.dart';
import 'app_router.dart';

class ServlyApp extends StatelessWidget {
  const ServlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Servly',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      onGenerateRoute: AppRouter.onGenerateRoute,
      initialRoute: '/',
    );
  }
}
