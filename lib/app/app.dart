import 'package:flutter/material.dart';

import 'router.dart';
import 'theme/aura_theme.dart';

class AuraApp extends StatelessWidget {
  const AuraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'AURA',
      debugShowCheckedModeBanner: false,
      theme: AuraTheme.light,
      darkTheme: AuraTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: auraRouter,
    );
  }
}
