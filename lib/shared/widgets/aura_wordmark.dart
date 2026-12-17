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
          image: const DecorationImage(
            image: AssetImage('assets/images/logoowny_2.jpg'),
            fit: BoxFit.cover
          ),

          boxShadow: [
            BoxShadow(
              color: AuraColors.accent.withValues(alpha: 0.32),
              blurRadius: 18,
            ),
          ],
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'Owny',
        style: TextStyle(
          fontSize: compact ? 18 : 20,
          fontWeight: FontWeight.w800,
          letterSpacing: 3.2,
        ),
      ),
    ],
  );
}
