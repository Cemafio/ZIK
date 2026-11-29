import 'package:flutter/material.dart';

import '../../app/theme/aura_theme.dart';

class AuraWordmark extends StatelessWidget {
  const AuraWordmark({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: compact ? 28 : 34,
        height: compact ? 28 : 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [AuraColors.highlight, AuraColors.accent, AuraColors.blue],
          ),
          boxShadow: [
            BoxShadow(
              color: AuraColors.accent.withValues(alpha: 0.32),
              blurRadius: 18,
            ),
          ],
        ),
        child: Icon(
          Icons.graphic_eq_rounded,
          size: compact ? 17 : 20,
          color: Colors.white,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'HIT Listener',
        style: TextStyle(
          fontSize: compact ? 15 : 17,
          fontWeight: FontWeight.w800,
          letterSpacing: 3.2,
        ),
      ),
    ],
  );
}
