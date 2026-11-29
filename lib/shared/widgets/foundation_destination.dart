import 'package:flutter/material.dart';

import '../../app/theme/aura_theme.dart';

class FoundationDestination extends StatelessWidget {
  const FoundationDestination({
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
    super.key,
  });

  final String eyebrow;
  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 46, color: AuraColors.highlight),
          const SizedBox(height: 22),
          Text(
            eyebrow,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AuraColors.highlight,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 12),
          Text(
            description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AuraPalette.of(context).muted,
            ),
          ),
        ],
      ),
    ),
  );
}
