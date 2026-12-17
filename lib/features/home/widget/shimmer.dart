// ============================================================
// Skeletons shimmer (chargement)
// ============================================================

import 'package:aura/app/theme/aura_theme.dart';
import 'package:flutter/material.dart';

/// Petite barre shimmerée, réutilisable.
/// `t` ∈ [-1, 1] : position du balayage.
class ShimmerBar extends StatelessWidget {
  const ShimmerBar({
    required this.t,
    required this.width,
    required this.height,
    this.radius = 6,
  });

  final double t;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final base = palette.raisedSurface;
    final highlight = Color.lerp(base, Colors.white, 0.16)!;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment(t - 1, 0),
          end: Alignment(t + 1, 0),
          colors: [base, highlight, base],
          stops: const [0.4, 0.5, 0.6],
        ),
      ),
    );
  }
}

/// Skeleton de la rail d'artistes (même gabarit que _ArtistRail).
class ArtistRailSkeleton extends StatefulWidget {
  const ArtistRailSkeleton();

  @override
  State<ArtistRailSkeleton> createState() => ArtistRailSkeletonState();
}

class ArtistRailSkeletonState extends State<ArtistRailSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = width >= 760 ? 250.0 : 214.0;
    return SizedBox(
      height: 270,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value * 2 - 1;
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 3,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, _) => ArtistCardSkeleton(width: cardWidth, t: t),
          );
        },
      ),
    );
  }
}

class ArtistCardSkeleton extends StatelessWidget {
  const ArtistCardSkeleton({required this.width, required this.t});
  final double width;
  final double t;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    return SizedBox(
      width: width,
      child: Container(
        decoration: BoxDecoration(
          color: palette.raisedSurface.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(24),
        ),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ShimmerBar(t: t, width: 150, height: 22, radius: 7),
            const SizedBox(height: 10),
            ShimmerBar(t: t, width: 100, height: 13, radius: 5),
          ],
        ),
      ),
    );
  }
}

/// Skeleton de la liste top songs.
class TopSongsSkeleton extends StatefulWidget {
  const TopSongsSkeleton();

  @override
  State<TopSongsSkeleton> createState() => TopSongsSkeletonState();
}

class TopSongsSkeletonState extends State<TopSongsSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value * 2 - 1;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: palette.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < 4; i++) ...[
                _TopSongSkeletonRow(t: t),
                if (i != 3)
                  Padding(
                    padding: const EdgeInsets.only(left: 70),
                    child: Divider(height: 1, color: palette.border),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _TopSongSkeletonRow extends StatelessWidget {
  const _TopSongSkeletonRow({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Center(
              child: ShimmerBar(t: t, width: 14, height: 14, radius: 4),
            ),
          ),
          const SizedBox(width: 12),
          ShimmerBar(t: t, width: 54, height: 54, radius: 11),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerBar(t: t, width: 170, height: 14),
                const SizedBox(height: 8),
                ShimmerBar(t: t, width: 110, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
