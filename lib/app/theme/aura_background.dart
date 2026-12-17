import 'dart:io';

import 'package:flutter/material.dart';

import '../aura_preferences_controller.dart';
import 'aura_theme.dart';

/// Shared app backdrop used by the main shell and the full-screen player.
class AuraBackground extends StatelessWidget {
  const AuraBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final preferences = AuraPreferencesController.instance;
    final palette = AuraPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final path = preferences.backgroundImagePath;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.9, -1.1),
              radius: 1.3,
              colors: isDark
                  ? [const Color.fromARGB(199, 0, 0, 0), palette.background]
                  : [const Color(0xFFF0EAF8), palette.background],
            ),
          ),
        ),
        if (path != null)
          Positioned.fill(
            child: Opacity(
              opacity: preferences.backgroundOpacity,
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        if (path != null)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    palette.background, // top : 100% opaque
                    palette.background.withValues(
                      alpha: 0.99,
                    ), // encore opaque
                    palette.background.withValues(
                      alpha: 0.10,
                    ), // photo pleinement visible
                  ],
                  stops: const [0.0, 0.16, 0.55],
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}
