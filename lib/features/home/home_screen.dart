import 'dart:async';
import 'dart:io';

import 'package:aura/features/artists/data/artist_repository.dart';
import 'package:aura/features/artists/domain/artist.dart';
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

  final _artistRepository = ArtistRepository();
  ArtistDirectory _directory = ArtistDirectory.empty;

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

      // Les profils ne doivent jamais empêcher d'afficher la musique.
      var directory = _directory;
      try {
        directory = await _artistRepository.directory();
      } catch (e, s) {
        debugPrint('AURA home artist profiles failed: $e\n$s');
      }

      final tracks = await repository.scan(directory: directory);
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _directory = directory;
        _hasPermission = true;
        _loading = false;
      });
    } catch (e, s) {
      debugPrint('AURA home load failed: $e\n$s');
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
      final topArtists = _topArtists(_tracks, _history, _directory);
      final topSongs = _topSongs(_tracks, _history);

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
                      const SizedBox(height: 30),
                      _HomeWelcome(wide: wide),
                      const SizedBox(height: 34),
                      // _FeaturedPanel(
                      //   onExplore: () => context.go('/discover'),
                      //   aspectRatio: wide ? 2.7 : 1.9,
                      // ),
                      // const SizedBox(height: 34),
                      SectionHeading(
                        'Your top artists',
                        action: 'All artists',
                        onAction: () => context.go('/library?view=Artists'),
                      ),

                      const SizedBox(height: 15),
                      if (topArtists.isEmpty)
                        _CollectionEmpty(
                          icon: Icons.people_outline_rounded,
                          title: _loading
                              ? 'Finding your artists…'
                              : 'Your artists will appear here',
                          detail: _hasPermission
                              ? 'Hit Listener builds this collection from artist tags in your local music.'
                              : 'Allow Hit Listener to read your local music to discover its artists.',
                          action: _hasPermission
                              ? 'Open library'
                              : 'Allow music access',
                          onTap: () => context.go('/library'),
                        )
                      else
                        _ArtistRail(
                          artists: topArtists,
                          onTap: (artist) => _play(artist.tracks, 0),
                        ),
                      const SizedBox(height: 30),
                      SectionHeading(
                        'Your top songs',
                        action: 'All songs',
                        onAction: () => context.go('/library'),
                      ),
                      const SizedBox(height: 15),
                      if (topSongs.isEmpty)
                        _CollectionEmpty(
                          icon: Icons.equalizer_rounded,
                          title: _loading
                              ? 'Finding your most played songs…'
                              : 'Your top songs will appear here',
                          detail: _hasPermission
                              ? 'Songs you listen to will rise to the top.'
                              : 'Allow Hit Listener to read your local music to build your chart.',
                          action: _hasPermission
                              ? 'Open library'
                              : 'Allow music access',
                          onTap: () => context.go('/library'),
                        )
                      else
                        _TopSongsList(
                          tracks: topSongs,
                          history: _history,
                          directory: _directory,
                          onTap: (index) => _play(topSongs, index),
                        ),                      
                      const SizedBox(height: 34),
                      // const SectionHeading('Pick up where you left off'),
                      // const SizedBox(height: 13),
                      // if (recentlyPlayed.isEmpty)
                      //   _CollectionEmpty(
                      //     icon: Icons.history_rounded,
                      //     title: _loading
                      //         ? 'Finding your local music…'
                      //         : 'Your listening history starts here',
                      //     detail: _hasPermission
                      //         ? 'Played tracks will appear here.'
                      //         : 'Allow AURA to read local music from your Library.',
                      //     action: _hasPermission
                      //         ? 'Open library'
                      //         : 'Allow music access',
                      //     onTap: () => context.go('/library'),
                      //   )
                      // else
                      //   _TrackRail(
                      //     tracks: recentlyPlayed,
                      //     onTap: (index) => _play(recentlyPlayed, index),
                      //   ),
                      // const SizedBox(height: 32),
                      // const SectionHeading('Made yours'),
                      // const SizedBox(height: 13),
                      // _QuickLinks(
                      //   onFavorites: () =>
                      //       context.go('/library?view=Favorites'),
                      //   onDiscover: () => context.go('/discover'),
                      // ),
                      // const SizedBox(height: 32),
                      // const SectionHeading('Recently added'),
                      // const SizedBox(height: 13),
                      // if (recentlyAdded.isEmpty)
                      //   _CollectionEmpty(
                      //     icon: Icons.library_music_outlined,
                      //     title: _loading
                      //         ? 'Scanning your music…'
                      //         : 'No recent music found',
                      //     detail: _hasPermission
                      //         ? 'New files added to this device appear here first.'
                      //         : 'Allow access to show music saved on this device.',
                      //     action: _hasPermission
                      //         ? 'Open library'
                      //         : 'Allow music access',
                      //     onTap: () => context.go('/library'),
                      //   )
                      // else
                      //   _TrackRail(
                      //     tracks: recentlyAdded,
                      //     onTap: (index) => _play(recentlyAdded, index),
                      //   ),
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

class _HomeWelcome extends StatelessWidget {
  const _HomeWelcome({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(wide ? 30 : 22, 24, 20, 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: palette.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [const Color(0xFF252039), const Color(0xFF151722)]
              : [const Color(0xFFECE5FA), const Color(0xFFF8F6FC)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -8,
            top: -12,
            child: Icon(
              Icons.graphic_eq_rounded,
              size: wide ? 112 : 88,
              color: AuraColors.highlight.withValues(alpha: 0.16),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: AuraColors.highlight,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    _greeting(),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AuraColors.highlight,
                      letterSpacing: 1.8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                'Settle into\nyour sound.',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontSize: wide ? 46 : 38,
                  height: 1.02,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                'A little space for the music you love.',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _greeting() {
  final hour = DateTime.now().hour;
  if (hour < 12) return 'GOOD MORNING';
  if (hour < 18) return 'GOOD AFTERNOON';
  return 'GOOD EVENING';
}

List<_HomeArtist> _topArtists(
  List<LocalTrack> tracks,
  ListeningHistoryController history,
  ArtistDirectory directory,
) {
  final groups = <String, List<LocalTrack>>{};
  for (final track in tracks) {
    final name = track.artist.trim();
    if (name.isEmpty || name.toLowerCase() == 'unknown artist') continue;
    groups.putIfAbsent(name.toLowerCase(), () => []).add(track);
  }
  final artists = groups.entries.map((entry) {
    final artistTracks = entry.value
      ..sort(
        (a, b) => history.playCount(b.id).compareTo(history.playCount(a.id)),
      );
    final plays = artistTracks.fold<int>(
      0,
      (total, track) => total + history.playCount(track.id),
    );
    final name = artistTracks.first.artist.trim();

    // 1. Photo du profil, 2. à défaut une pochette de ses morceaux.
    String? portrait = directory.photoFor(name);
    if (portrait == null || portrait.isEmpty) {
      portrait = null;
      for (final track in artistTracks) {
        final path = track.artworkPath;
        if (path != null && path.isNotEmpty) {
          portrait = path;
          break;
        }
      }
    }
    return _HomeArtist(
      name: name,
      tracks: List.unmodifiable(artistTracks),
      playCount: plays,
      portraitPath: portrait,
    );
  }).toList();
  artists.sort((a, b) {
    final plays = b.playCount.compareTo(a.playCount);
    if (plays != 0) return plays;
    final trackCount = b.tracks.length.compareTo(a.tracks.length);
    if (trackCount != 0) return trackCount;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return artists.take(10).toList(growable: false);
}

List<LocalTrack> _topSongs(
  List<LocalTrack> tracks,
  ListeningHistoryController history,
) {
  final playedTracks = tracks
      .where((track) => history.playCount(track.id) > 0)
      .toList();
  playedTracks.sort((a, b) {
    final plays = history.playCount(b.id).compareTo(history.playCount(a.id));
    if (plays != 0) return plays;
    return (b.dateAdded ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
      a.dateAdded ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  });
  return playedTracks.take(5).toList(growable: false);
}

class _HomeArtist {
  const _HomeArtist({
    required this.name,
    required this.tracks,
    required this.playCount,
    required this.portraitPath,
  });

  final String name;
  final List<LocalTrack> tracks;
  final int playCount;
  final String? portraitPath;
}

class _ArtistRail extends StatelessWidget {
  const _ArtistRail({required this.artists, required this.onTap});

  final List<_HomeArtist> artists;
  final ValueChanged<_HomeArtist> onTap;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = width >= 760 ? 250.0 : 214.0;
    return SizedBox(
      height: 270,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: artists.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, index) => _ArtistCard(
          artist: artists[index],
          rank: index + 1,
          width: cardWidth,
          onTap: () => onTap(artists[index]),
        ),
      ),
    );
  }
}

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({
    required this.artist,
    required this.rank,
    required this.width,
    required this.onTap,
  });

  final _HomeArtist artist;
  final int rank;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final portraitPath = artist.portraitPath;
    return SizedBox(
      width: width,
      child: Material(
        color: AuraPalette.of(context).raisedSurface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (portraitPath == null)
                const _ArtistPortraitFallback()
              else
                Image.file(
                  File(portraitPath),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const _ArtistPortraitFallback(),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.32),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.82),
                    ],
                    stops: const [0, 0.46, 1],
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 17,
                child: Text(
                  rank.toString().padLeft(2, '0'),
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: Colors.white,
                    fontSize: 42,
                    fontWeight: FontWeight.w800,
                    shadows: const [
                      Shadow(color: Colors.black54, blurRadius: 12),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 12,
                bottom: 16,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            artist.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${artist.tracks.length} songs · ${artist.playCount} plays',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.play_circle_fill_rounded,
                      size: 42,
                      color: Colors.white.withValues(alpha: 0.94),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtistPortraitFallback extends StatelessWidget {
  const _ArtistPortraitFallback();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AuraColors.accent.withValues(alpha: 0.62),
          const Color(0xFF20232D),
          const Color(0xFF11131B),
        ],
      ),
    ),
    child: Center(
      child: Icon(
        Icons.person_rounded,
        size: 92,
        color: Colors.white.withValues(alpha: 0.48),
      ),
    ),
  );
}

class _TopSongsList extends StatelessWidget {
  const _TopSongsList({
    required this.tracks,
    required this.history,
    required this.directory,
    required this.onTap,
  });

  final List<LocalTrack> tracks;
  final ListeningHistoryController history;
  final ArtistDirectory directory;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          for (var index = 0; index < tracks.length; index++) ...[
            _TopSongRow(
              track: tracks[index],
              rank: index + 1,
              plays: history.playCount(tracks[index].id),
              artistPhoto: directory.photoFor(tracks[index].artist),
              onTap: () => onTap(index),
            ),
            if (index != tracks.length - 1)
              Padding(
                padding: const EdgeInsets.only(left: 70),
                child: Divider(height: 1, color: palette.border),
              ),
          ],
        ],
      ),
    );
  }
}

class _TopSongRow extends StatelessWidget {
  const _TopSongRow({
    required this.track,
    required this.rank,
    required this.plays,
    required this.onTap,
    this.artistPhoto,
  });

  final LocalTrack track;
  final int rank;
  final int plays;
  final String? artistPhoto;
  final VoidCallback onTap; 

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final artworkPath = (track.artworkPath != null && track.artworkPath!.isNotEmpty)
        ? track.artworkPath
        : artistPhoto;    
    
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: Text(
                  '$rank',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: rank == 1 ? AuraColors.highlight : palette.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: SizedBox.square(
                  dimension: 54,
                  child: artworkPath == null || artworkPath.isEmpty
                      ? const _TopSongArtworkFallback()
                      : Image.file(
                          File(artworkPath),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const _TopSongArtworkFallback(),
                        ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${track.artist} · $plays ${plays == 1 ? 'play' : 'plays'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.play_arrow_rounded, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopSongArtworkFallback extends StatelessWidget {
  const _TopSongArtworkFallback();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF20232D),
    child: Icon(Icons.music_note_rounded, color: Color(0xFFBBC1D4)),
  );
}

// ignore: unused_element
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

// ignore: unused_element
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

// ignore: unused_element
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
