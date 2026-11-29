import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/aura_theme.dart';
import '../player/audio_playback_controller.dart';
import 'domain/local_track.dart';

class LibrarySearchScreen extends StatefulWidget {
  const LibrarySearchScreen({required this.tracks, super.key});

  final List<LocalTrack> tracks;

  @override
  State<LibrarySearchScreen> createState() => _LibrarySearchScreenState();
}

class _LibrarySearchScreenState extends State<LibrarySearchScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final results = widget.tracks
        .where(
          (track) =>
              track.title.toLowerCase().contains(query) ||
              track.artist.toLowerCase().contains(query) ||
              track.album.toLowerCase().contains(query),
        )
        .toList(growable: false);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final palette = AuraPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                wide ? 40 : 24,
                18,
                wide ? 40 : 24,
                8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'Back to library',
                        onPressed: context.pop,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Search music',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 56),
                    child: Text(
                      'Find a song, artist, or album in your library',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: palette.muted),
                    ),
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'What do you want to hear?',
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
                  const SizedBox(height: 16),
                  Text(
                    _query.isEmpty
                        ? 'Your library'
                        : '${results.length} results',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: results.isEmpty
                  ? _SearchEmptyState(hasQuery: _query.isNotEmpty)
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 40 : 24,
                        4,
                        wide ? 40 : 24,
                        28,
                      ),
                      itemCount: results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final track = results[index];
                        return Material(
                          color: palette.raisedSurface.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            key: ValueKey(track.id),
                            onTap: () => _play(results, index),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 3,
                            ),
                            leading: _SearchArtwork(path: track.artworkPath),
                            title: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${track.artist} · ${track.album}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: palette.muted),
                            ),
                            trailing: const Icon(Icons.play_arrow_rounded),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SearchArtwork extends StatelessWidget {
  const _SearchArtwork({this.path});

  final String? path;

  @override
  Widget build(BuildContext context) {
    final artworkPath = path;
    return ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: SizedBox.square(
        dimension: 50,
        child: artworkPath == null
            ? const _SearchArtworkFallback()
            : Image.file(
                File(artworkPath),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const _SearchArtworkFallback(),
              ),
      ),
    );
  }
}

class _SearchArtworkFallback extends StatelessWidget {
  const _SearchArtworkFallback();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF20232D),
    child: Icon(Icons.music_note_rounded, color: Color(0xFFBBC1D4)),
  );
}

class _SearchEmptyState extends StatelessWidget {
  const _SearchEmptyState({required this.hasQuery});

  final bool hasQuery;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasQuery ? Icons.search_off_rounded : Icons.library_music_rounded,
            size: 42,
            color: palette.muted,
          ),
          const SizedBox(height: 12),
          Text(
            hasQuery ? 'No matching music' : 'Your library is empty',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            hasQuery
                ? 'Try another title, artist, or album.'
                : 'Add music to your device and scan your library.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: palette.muted),
          ),
        ],
      ),
    );
  }
}
