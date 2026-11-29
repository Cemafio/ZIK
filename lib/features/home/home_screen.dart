import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/aura_theme.dart';
import '../../shared/widgets/aura_wordmark.dart';
import '../../shared/widgets/section_heading.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(wide ? 40 : 24, 20, wide ? 40 : 24, 40),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [const AuraWordmark(), const Spacer(), _ProfileButton(onTap: () => context.go('/profile'))]),
                    const SizedBox(height: 42),
                    Text('GOOD EVENING', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AuraColors.highlight, letterSpacing: 2.2, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('Settle into\nyour sound.', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontSize: wide ? 48 : 40, height: 1.02)),
                    const SizedBox(height: 26),
                    _FeaturedPanel(onExplore: () => context.go('/discover'), aspectRatio: wide ? 2.7 : 1.9),
                    const SizedBox(height: 34),
                    const SectionHeading('Pick up where you left off'),
                    const SizedBox(height: 13),
                    _CollectionEmpty(
                      icon: Icons.history_rounded,
                      title: 'Your listening history starts here',
                      detail: 'Recently played albums and tracks will appear once you listen.',
                      action: 'Explore your library',
                      onTap: () => context.go('/library'),
                    ),
                    const SizedBox(height: 32),
                    const SectionHeading('Made yours'),
                    const SizedBox(height: 13),
                    _QuickLinks(onFavorites: () => context.go('/library?view=Favorites'), onDiscover: () => context.go('/discover')),
                    const SizedBox(height: 32),
                    const SectionHeading('Recently added'),
                    const SizedBox(height: 13),
                    _CollectionEmpty(
                      icon: Icons.library_music_outlined,
                      title: 'New arrivals will land here',
                      detail: 'AURA will surface music from your collection as soon as it is available.',
                      action: 'Open library',
                      onTap: () => context.go('/library'),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      });
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: 'Your preferences',
        onPressed: onTap,
        icon: const Icon(Icons.tune_rounded),
        style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.06)),
      );
}

class _FeaturedPanel extends StatelessWidget {
  const _FeaturedPanel({required this.onExplore, required this.aspectRatio});
  final VoidCallback onExplore;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: aspectRatio,
        child: Semantics(
          button: true,
          label: 'Explore music for your collection',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onExplore,
              borderRadius: BorderRadius.circular(30),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF412A60), Color(0xFF20243E), Color(0xFF141622)]),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: Stack(clipBehavior: Clip.hardEdge, children: [
                  Positioned(right: -48, top: -115, child: Container(width: 280, height: 280, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AuraColors.highlight.withValues(alpha: 0.13), width: 1), boxShadow: [BoxShadow(color: AuraColors.accent.withValues(alpha: 0.2), blurRadius: 75, spreadRadius: 28)]))),
                  Positioned(right: 34, top: 20, bottom: 0, child: Icon(Icons.graphic_eq_rounded, size: 112, color: Colors.white.withValues(alpha: 0.14))),
                  Positioned(left: 24, right: 20, bottom: 22, child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('AURA / YOUR COLLECTION', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AuraColors.highlight, letterSpacing: 1.7, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('A new way to listen.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 23)),
                    const SizedBox(height: 4),
                    Text('Find your way in.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AuraColors.muted)),
                  ])),
                  Positioned(right: 18, top: 18, child: Container(width: 34, height: 34, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.arrow_outward_rounded, size: 17))),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _CollectionEmpty extends StatelessWidget {
  const _CollectionEmpty({required this.icon, required this.title, required this.detail, required this.action, required this.onTap});
  final IconData icon;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.035), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white.withValues(alpha: 0.055))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: AuraColors.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: AuraColors.highlight, size: 21)),
          const SizedBox(width: 15),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 5),
            Text(detail, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AuraColors.muted, height: 1.35)),
            const SizedBox(height: 5),
            TextButton(onPressed: onTap, style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 34), alignment: Alignment.centerLeft), child: Text(action)),
          ])),
        ]),
      );
}

class _QuickLinks extends StatelessWidget {
  const _QuickLinks({required this.onFavorites, required this.onDiscover});
  final VoidCallback onFavorites;
  final VoidCallback onDiscover;

  @override
  Widget build(BuildContext context) {
    final links = [
      _QuickLink(icon: Icons.favorite_border_rounded, title: 'Favorites', caption: 'Your saved tracks', onTap: onFavorites),
      _QuickLink(icon: Icons.explore_outlined, title: 'Discover', caption: 'Explore by mood', onTap: onDiscover),
    ];
    return Row(children: [
      for (var i = 0; i < links.length; i++) ...[
        if (i > 0) const SizedBox(width: 12),
        Expanded(child: links[i]),
      ],
    ]);
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({required this.icon, required this.title, required this.caption, required this.onTap});
  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AuraColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: AuraColors.highlight, size: 21),
            const SizedBox(height: 14),
            Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(caption, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AuraColors.muted)),
          ])),
        ),
      );
}
