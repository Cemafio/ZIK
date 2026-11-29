import 'package:flutter/material.dart';

import '../../shared/widgets/foundation_destination.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => const FoundationDestination(
        eyebrow: 'MAKE IT YOURS',
        title: 'Your space',
        description: 'Personal listening preferences will be gathered here.',
        icon: Icons.tune_rounded,
      );
}
