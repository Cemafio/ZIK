import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/aura_theme.dart';

class AuraShell extends StatelessWidget {
  const AuraShell({required this.child, super.key});

  final Widget child;

  static const _destinations = [
    (label: 'Home', icon: Icons.grid_view_rounded, path: '/home'),
    (label: 'Discover', icon: Icons.explore_outlined, path: '/discover'),
    (label: 'Library', icon: Icons.album_outlined, path: '/library'),
    (label: 'You', icon: Icons.person_outline_rounded, path: '/profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final selected = _destinations.indexWhere((item) => item.path == location).clamp(0, 3).toInt();
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.9, -1.1),
            radius: 1.3,
            colors: [Color(0xFF211737), AuraColors.background],
          ),
        ),
        child: SafeArea(bottom: false, child: child),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (index) => context.go(_destinations[index].path),
        destinations: [
          for (final item in _destinations)
            NavigationDestination(icon: Icon(item.icon), label: item.label),
        ],
      ),
    );
  }
}
