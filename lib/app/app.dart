import 'package:flutter/material.dart';

import 'aura_preferences_controller.dart';
import 'router.dart';
import 'theme/aura_theme.dart';

class AuraApp extends StatelessWidget {
  const AuraApp({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: AuraPreferencesController.instance,
    builder: (context, _) => MaterialApp.router(
      title: 'OWNY',
      debugShowCheckedModeBanner: false,
      theme: AuraTheme.light,
      darkTheme: AuraTheme.dark,
      themeMode: AuraPreferencesController.instance.themeMode,
      routerConfig: auraRouter,

    ),
  );
}
