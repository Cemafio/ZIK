import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/aura_theme.dart';
import '../../features/library/data/local_music_repository.dart';
import '../../features/library/domain/local_track.dart';
import '../../features/player/audio_playback_controller.dart';
import '../../features/player/listening_history_controller.dart';
import '../../shared/widgets/aura_wordmark.dart';
import '../../shared/widgets/section_heading.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _history = ListeningHistoryController.instance;
  List<LocalTrack> _tracks = const [];
  bool _hasPermission = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _history.addListener(_onHistoryChanged);
    unawaited(_history.load());
    unawaited(_loadLibrary());
  }

  @override
  void dispose() {
    _history.removeListener(_onHistoryChanged);
    super.dispose();
  }

  void _onHistoryChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLibrary() async {
    try {
      final repository = LocalMusicRepository();
      final allowed = await repository.hasLibraryPermission();
      if (!mounted) return;
      if (!allowed) {
        setState(() {
          _hasPermission = false;
          _loading = false;
        });
        return;
      }
      final tracks = await repository.scan();
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _hasPermission = true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _play(List<LocalTrack> tracks, int index) async {
    try {
      await AudioPlaybackController.instance.playQueue(tracks, index);
      if (mounted) await context.push('/now-playing');
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not play this track: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 760;
      final byId = {for (final track in _tracks) track.id: track};
      final recentlyPlayed = _history.recentTrackIds
          .map((id) => byId[id])
          .whereType<LocalTrack>()
          .toList(growable: false);
      final recentlyAdded = _tracks.take(12).toList(growable: false);
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 40 : 24,
                    20,
                    wide ? 40 : 24,
                    40,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const AuraWordmark(),
                          const Spacer(),
                          _ProfileButton(onTap: () => context.go('/profile')),
                        ],
                      ),
                      const SizedBox(height: 42),
                      Text(
                        _greeting(),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: AuraColors.highlight,
                              letterSpacing: 2.2,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Settle into\nyour sound.',
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(fontSize: wide ? 48 : 40, height: 1.02),
                      ),
                      const SizedBox(height: 26),
                      _FeaturedPanel(
                        onExplore: () => context.go('/discover'),
                        aspectRatio: wide ? 2.7 : 1.9,
                      ),
                      const SizedBox(height: 34),
                      const SectionHeading('Pick up where you left off'),
                      const SizedBox(height: 13),
                      if (recentlyPlayed.isEmpty)
                        _CollectionEmpty(
                          icon: Icons.history_rounded,
                          title: _loading
                              ? 'Finding your local music…'
                              : 'Your listening history starts here',
                          detail: _hasPermission
                              ? 'Played tracks will appear here.'
                              : 'Allow AURA to read local music from your Library.',
                          action: _hasPermission
                              ? 'Open library'
                              : 'Allow music access',
                          onTap: () => context.go('/library'),
                        )
                      else
                        _TrackRail(
                          tracks: recentlyPlayed,
                          onTap: (index) => _play(recentlyPlayed, index),
                        ),
                      const SizedBox(height: 32),
                      const SectionHeading('Made yours'),
                      const SizedBox(height: 13),
                      _QuickLinks(
                        onFavorites: () =>
                            context.go('/library?view=Favorites'),
                        onDiscover: () => context.go('/discover'),
                      ),
                      const SizedBox(height: 32),
                      const SectionHeading('Recently added'),
                      const SizedBox(height: 13),
                      if (recentlyAdded.isEmpty)
                        _CollectionEmpty(
                          icon: Icons.library_music_outlined,
                          title: _loading
                              ? 'Scanning your music…'
                              : 'No recent music found',
                          detail: _hasPermission
                              ? 'New files added to this device appear here first.'
                              : 'Allow access to show music saved on this device.',
                          action: _hasPermission
                              ? 'Open library'
                              : 'Allow music access',
                          onTap: () => context.go('/library'),
                        )
                      else
                        _TrackRail(
                          tracks: recentlyAdded,
                          onTap: (index) => _play(recentlyAdded, index),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

String _greeting() {
  final hour = DateTime.now().hour;
  if (hour < 12) return 'GOOD MORNING';
  if (hour < 18) return 'GOOD AFTERNOON';
  return 'GOOD EVENING';
}

class _TrackRail extends StatelessWidget {
  const _TrackRail({required this.tracks, required this.onTap});
  final List<LocalTrack> tracks;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tracks.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final track = tracks[index];
          return SizedBox(
            width: 238,
            child: Material(
              color: palette.raisedSurface.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: () => onTap(index),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 56,
                          height: 56,
                          child: track.artworkPath == null
                              ? _RailArtworkFallback(palette: palette)
                              : Image.file(
                                  File(track.artworkPath!),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      _RailArtworkFallback(palette: palette),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: palette.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RailArtworkFallback extends StatelessWidget {
  const _RailArtworkFallback({required this.palette});
  final AuraPalette palette;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: palette.surface,
    child: Icon(Icons.music_note_rounded, color: palette.muted),
  );
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: 'Your preferences',
    onPressed: onTap,
    icon: const Icon(Icons.tune_rounded),
    style: IconButton.styleFrom(
      backgroundColor: AuraPalette.of(context).overlay.withValues(alpha: 0.06),
    ),
  );
}

class _FeaturedPanel extends StatelessWidget {
  const _FeaturedPanel({required this.onExplore, required this.aspectRatio});
  final VoidCallback onExplore;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AspectRatio(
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
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [
                          Color(0xFF412A60),
                          Color(0xFF20243E),
                          Color(0xFF141622),
                        ]
                      : const [
                          Color(0xFFE8DDF7),
                          Color(0xFFDCE3F6),
                          Color(0xFFF6F4FA),
                        ],
                ),
                border: Border.all(color: palette.border),
              ),
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    right: -48,
                    top: -115,
                    child: Container(
                      width: 280,
                      height: 280,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AuraColors.highlight.withValues(alpha: 0.13),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AuraColors.accent.withValues(alpha: 0.2),
                            blurRadius: 75,
                            spreadRadius: 28,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 34,
                    top: 20,
                    bottom: 0,
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      size: 112,
                      color: palette.overlay.withValues(alpha: 0.14),
                    ),
                  ),
                  Positioned(
                    left: 24,
                    right: 20,
                    bottom: 22,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'AURA / YOUR COLLECTION',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: AuraColors.highlight,
                                letterSpacing: 1.7,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'A new way to listen.',
                          style: Theme.of(
                            context,
                          ).textTheme.headlineMedium?.copyWith(fontSize: 23),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Find your way in.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: palette.muted),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 18,
                    top: 18,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: palette.overlay.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_outward_rounded, size: 17),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionEmpty extends StatelessWidget {
  const _CollectionEmpty({
    required this.icon,
    required this.title,
    required this.detail,
    required this.action,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AuraColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AuraColors.highlight, size: 21),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  detail,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.muted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 5),
                TextButton(
                  onPressed: onTap,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 34),
                    alignment: Alignment.centerLeft,
                  ),
                  child: Text(action),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickLinks extends StatelessWidget {
  const _QuickLinks({required this.onFavorites, required this.onDiscover});
  final VoidCallback onFavorites;
  final VoidCallback onDiscover;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _QuickLink(
          icon: Icons.favorite_border_rounded,
          title: 'Favorites',
          caption: 'Your saved tracks',
          onTap: onFavorites,
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _QuickLink(
          icon: Icons.explore_outlined,
          title: 'Discover',
          caption: 'Explore your music',
          onTap: onDiscover,
        ),
      ),
    ],
  );
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.title,
    required this.caption,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AuraPalette.of(context).raisedSurface.withValues(alpha: 0.9),
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AuraColors.highlight, size: 21),
            const SizedBox(height: 14),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 3),
            Text(
              caption,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AuraPalette.of(context).muted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
