import 'package:aura/app/theme/aura_theme.dart';
import 'package:flutter/material.dart';

class PinnedLibraryHeaderDelegate extends SliverPersistentHeaderDelegate {
  const PinnedLibraryHeaderDelegate({
    required this.extent,
    required this.child,
  });

  final double extent;
  final Widget child;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // Couleur de fond de ta page — s'adapte au thème clair/sombre.
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            bg,
            bg,
            bg.withValues(alpha: 0.55),
            bg.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.78, 0.90, 1.0],
        ),
      ),
      child: SizedBox.expand(child: child),
    );
  }

  @override
  bool shouldRebuild(covariant PinnedLibraryHeaderDelegate oldDelegate) =>
      oldDelegate.extent != extent || oldDelegate.child != child;
}
