import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/aura_theme.dart';
import '../library/data/local_music_repository.dart';
import '../library/domain/local_track.dart';
import '../player/audio_playback_controller.dart';
import '../../shared/widgets/section_heading.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _selectedMood;
  String? _selectedGenre;
  List<LocalTrack> _tracks = const [];
  bool _loadingTracks = true;

  static const _genres = [
    (
      'Ambient',
      'Open space, slow pulse',
      Color(0xFF6B58A8),
      Icons.blur_on_rounded,
    ),
    ('Jazz', 'After hours, in motion', Color(0xFF986443), Icons.waves_rounded),
    (
      'Electronic',
      'New shapes of sound',
      Color(0xFF425C9D),
      Icons.graphic_eq_rounded,
    ),
    (
      'Soul',
      'Warmth in every note',
      Color(0xFF9A4D72),
      Icons.favorite_border_rounded,
    ),
    (
      'Classical',
      'A moment to breathe',
      Color(0xFF486F69),
      Icons.piano_rounded,
    ),
    (
      'Indie',
      'A little off the map',
      Color(0xFF766746),
      Icons.nights_stay_outlined,
    ),
  ];

  static const _moods = ['Focus', 'Unwind', 'Move', 'Dream'];

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocalMusic());
  }

  Future<void> _loadLocalMusic() async {
    try {
      final repository = LocalMusicRepository();
      if (!await repository.hasLibraryPermission()) {
        if (mounted) setState(() => _loadingTracks = false);
        return;
      }
      final tracks = await repository.scan();
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _loadingTracks = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingTracks = false);
    }
  }

  Future<void> _playTrack(List<LocalTrack> tracks, int index) async {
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
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final palette = AuraPalette.of(context);
    final genres = _genres
        .where(
          (genre) =>
              genre.$1.toLowerCase().contains(query) ||
              genre.$2.toLowerCase().contains(query),
        )
        .toList();
    final localMatches = _tracks
        .where((track) {
          final searchable =
              '${track.title} ${track.artist} ${track.album} ${track.genre ?? ''}'
                  .toLowerCase();
          final matchesQuery = query.isEmpty || searchable.contains(query);
          final trackGenres = (track.genre ?? '')
              .toLowerCase()
              .split(',')
              .map((genre) => genre.trim());
          final matchesGenre =
              _selectedGenre == null ||
              trackGenres.contains(_selectedGenre!.toLowerCase());
          return matchesQuery && matchesGenre;
        })
        .toList(growable: false);
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 40 : 24,
                  34,
                  wide ? 40 : 24,
                  42,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FIND YOUR NEXT\nFREQUENCY',
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(fontSize: wide ? 44 : 36, height: 1.06),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'A little curiosity can change the whole mood.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyLarge?.copyWith(color: palette.muted),
                    ),
                    const SizedBox(height: 26),
                    TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search music and genres',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    const SizedBox(height: 29),
                    const SectionHeading('Set the mood'),
                    const SizedBox(height: 13),
                    Wrap(
                      spacing: 9,
                      runSpacing: 9,
                      children: [
                        for (final mood in _moods)
                          ChoiceChip(
                            label: Text(mood),
                            selected: mood == _selectedMood,
                            onSelected: (selected) => setState(() {
                              _selectedMood = selected ? mood : null;
                              _selectedGenre = null;
                            }),
                          ),
                      ],
                    ),
                    if (_selectedMood case final mood?) ...[
                      const SizedBox(height: 13),
                      _MoodNote(
                        label:
                            '$mood selected. Mood tags are not embedded in local music files; browse your songs and choose what fits.',
                        onBrowse: () => context.go('/library'),
                      ),
                    ] else if (_selectedGenre case final genre?) ...[
                      const SizedBox(height: 13),
                      _MoodNote(
                        label:
                            '$genre selected. Matching local genre tags appear below.',
                        onBrowse: () => context.go('/library'),
                      ),
                    ],
                    const SizedBox(height: 31),
                    SectionHeading(
                      query.isEmpty ? 'Browse by sound' : 'Matching genres',
                    ),
                    const SizedBox(height: 13),
                    if (genres.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          'No genres match that search.',
                          style: TextStyle(color: palette.muted),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth > 720 ? 3 : 2;
                          final spacing = 12.0;
                          final width =
                              (constraints.maxWidth - spacing * (columns - 1)) /
                              columns;
                          return Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (final genre in genres)
                                SizedBox(
                                  width: width,
                                  child: _GenreTile(
                                    name: genre.$1,
                                    note: genre.$2,
                                    color: genre.$3,
                                    icon: genre.$4,
                                    selected: _selectedGenre == genre.$1,
                                    onTap: () => setState(() {
                                      _selectedGenre = genre.$1;
                                      _selectedMood = null;
                                    }),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    if (_query.isNotEmpty || _selectedGenre != null) ...[
                      const SizedBox(height: 28),
                      const SectionHeading('Matches in your library'),
                      const SizedBox(height: 12),
                      if (_loadingTracks)
                        const Center(child: CircularProgressIndicator())
                      else if (localMatches.isEmpty)
                        Text(
                          'No matching local tracks. Songs without genre tags are still available in Library.',
                          style: TextStyle(color: palette.muted),
                        )
                      else
                        for (
                          var index = 0;
                          index < localMatches.length && index < 8;
                          index++
                        )
                          _DiscoverTrackRow(
                            track: localMatches[index],
                            onTap: () => _playTrack(localMatches, index),
                          ),
                    ] else if (_tracks.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const SectionHeading('Recently added to your device'),
                      const SizedBox(height: 12),
                      for (
                        var index = 0;
                        index < _tracks.length && index < 6;
                        index++
                      )
                        _DiscoverTrackRow(
                          track: _tracks[index],
                          onTap: () => _playTrack(_tracks, index),
                        ),
                    ],
                    const SizedBox(height: 31),
                    _DiscoverFooter(onBrowse: () => context.go('/library')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DiscoverTrackRow extends StatelessWidget {
  const _DiscoverTrackRow({required this.track, required this.onTap});

  final LocalTrack track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AuraPalette.of(context).raisedSurface,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: track.artworkPath == null
                      ? ColoredBox(
                          color: AuraPalette.of(context).surface,
                          child: Icon(
                            Icons.music_note_rounded,
                            color: AuraPalette.of(context).muted,
                          ),
                        )
                      : Image.file(
                          File(track.artworkPath!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: AuraPalette.of(context).surface,
                            child: Icon(
                              Icons.music_note_rounded,
                              color: AuraPalette.of(context).muted,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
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
                      track.genre?.isNotEmpty == true
                          ? '${track.artist} · ${track.genre}'
                          : track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AuraPalette.of(context).muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_arrow_rounded, color: AuraColors.highlight),
            ],
          ),
        ),
      ),
    ),
  );
}

class _GenreTile extends StatelessWidget {
  const _GenreTile({
    required this.name,
    required this.note,
    required this.color,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final String note;
  final Color color;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(21),
      onTap: onTap,
      child: Ink(
        height: 112,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: selected ? 0.56 : 0.38),
              AuraPalette.of(context).raisedSurface,
            ],
          ),
          borderRadius: BorderRadius.circular(21),
          border: Border.all(
            color: selected
                ? AuraColors.highlight.withValues(alpha: 0.55)
                : AuraPalette.of(context).border,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: 11,
              top: 11,
              child: Icon(
                icon,
                size: 42,
                color: AuraPalette.of(context).overlay.withValues(alpha: 0.2),
              ),
            ),
            Positioned(
              left: 15,
              right: 12,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AuraPalette.of(context).muted,
                    ),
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

class _MoodNote extends StatelessWidget {
  const _MoodNote({required this.label, required this.onBrowse});
  final String label;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AuraColors.accent.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Icon(Icons.auto_awesome_rounded, color: AuraColors.highlight, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        IconButton(
          tooltip: 'Open library',
          onPressed: onBrowse,
          icon: const Icon(Icons.arrow_forward_rounded, size: 20),
        ),
      ],
    ),
  );
}

class _DiscoverFooter extends StatelessWidget {
  const _DiscoverFooter({required this.onBrowse});
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF1E1C30), Color(0xFF141622)]
              : [palette.raisedSurface, palette.surface],
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.headphones_rounded, color: AuraColors.highlight, size: 25),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Start with what you love',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  'Your local music is always the best place to begin.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Go to library',
            onPressed: onBrowse,
            icon: const Icon(Icons.arrow_forward_rounded),
          ),
        ],
      ),
    );
  }
}
