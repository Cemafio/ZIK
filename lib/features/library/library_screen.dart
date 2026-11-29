import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/aura_theme.dart';
import 'data/local_music_repository.dart';
import 'domain/local_track.dart';
import 'package:permission_handler/permission_handler.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({this.initialCategory, super.key});

  final String? initialCategory;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _searchController = TextEditingController();
  final _repository = LocalMusicRepository();
  String _query = '';
  late String _category;
  bool _permissionChecked = false;
  bool _hasPermission = false;
  bool _loading = true;
  String? _error;
  List<LocalTrack> _tracks = const [];

  static const _categories = [
    'Songs',
    'Albums',
    'Artists',
    'Playlists',
    'Favorites',
    'Folders',
  ];

  @override
  void initState() {
    super.initState();
    _category = _categories.contains(widget.initialCategory)
        ? widget.initialCategory!
        : 'Songs';
    unawaited(_checkExistingPermission());
  }

  @override
  void didUpdateWidget(covariant LibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCategory != widget.initialCategory) {
      _category = _categories.contains(widget.initialCategory)
          ? widget.initialCategory!
          : 'Songs';
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _checkExistingPermission() async {
    try {
      final granted = await _repository.hasLibraryPermission();
      if (!mounted) return;
      setState(() {
        _permissionChecked = true;
        _hasPermission = granted;
        _loading = granted; // <-- le correctif : pas de loading sans permission
      });
      if (granted) await _scan();
    } catch (e, s) {
      debugPrint('AURA permission check failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _permissionChecked = true;
        _loading = false;
        _error = 'AURA could not check access to your music library.\n$e';
      });
    }
  }

  Future<void> _requestAccess() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final granted = await _repository.requestLibraryPermission();
      if (!mounted) return;
      setState(() {
        _permissionChecked = true;
        _hasPermission = granted;
        _loading = false;
      });
      if (granted) {
        await _scan();
      } else if (await _repository.isPermanentlyDenied()) {
        // Android n'affichera plus la boîte de dialogue : on ouvre les réglages.
        await openAppSettings();
      }
    } catch (e, s) {
      debugPrint('AURA permission request failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'AURA could not access your music.\n$e';
      });
    }
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tracks = await _repository.scan();
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _loading = false;
      });
    } catch (e, s) {
      debugPrint('AURA scan failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'AURA could not read the music library.\n$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final query = _query.trim().toLowerCase();
    final matchingTracks = _tracks
        .where(
          (track) =>
              track.title.toLowerCase().contains(query) ||
              track.artist.toLowerCase().contains(query) ||
              track.album.toLowerCase().contains(query),
        )
        .toList(growable: false);
    final albums = _groupTracks(matchingTracks, (track) => track.album);
    final artists = _groupTracks(matchingTracks, (track) => track.artist);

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
                  18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'YOUR MUSIC',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: AuraColors.highlight,
                                      letterSpacing: 2,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Library',
                                style: Theme.of(context).textTheme.headlineLarge
                                    ?.copyWith(fontSize: wide ? 46 : 40),
                              ),
                            ],
                          ),
                        ),
                        if (_hasPermission)
                          IconButton.filledTonal(
                            tooltip: 'Rescan music library',
                            onPressed: _loading ? null : _scan,
                            icon: const Icon(Icons.refresh_rounded),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.06,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 23),
                    TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search songs, albums, artists',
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
                    const SizedBox(height: 19),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final category in _categories) ...[
                            if (category != _categories.first)
                              const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text(category),
                              selected: _category == category,
                              onSelected: (_) {
                                setState(() => _category = category);
                                context.go(
                                  category == 'Songs'
                                      ? '/library'
                                      : '/library?view=$category',
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!_permissionChecked || _loading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _LoadingLibrary(),
          )
        else if (!_hasPermission)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _PermissionLibrary(onGrant: _requestAccess),
          )
        else if (_error != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _LibraryMessage(
              icon: Icons.music_off_rounded,
              title: 'Music could not load',
              detail: _error!,
              action: 'Try again',
              onAction: _hasPermission ? _scan : _checkExistingPermission,
            ),
          )
        else if (_tracks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _LibraryMessage(
              icon: Icons.album_outlined,
              title: 'No music found yet',
              detail:
                  'AURA checked your music library and did not find any audio tracks.',
              action: 'Scan again',
              onAction: _scan,
            ),
          )
        else if (_category == 'Songs')
          _buildTrackList(matchingTracks)
        else if (_category == 'Albums')
          _buildCollectionList(albums, isAlbum: true)
        else if (_category == 'Artists')
          _buildCollectionList(artists, isAlbum: false)
        else
          SliverFillRemaining(
            hasScrollBody: false,
            child: _LibraryMessage(
              icon: _category == 'Favorites'
                  ? Icons.favorite_border_rounded
                  : Icons.queue_music_rounded,
              title: _query.isEmpty
                  ? 'Your $_category will appear here'
                  : 'No matches in $_category',
              detail: _category == 'Favorites'
                  ? 'Save tracks as favorites while listening. Your device music is available in Songs.'
                  : 'This collection is not available yet. Your device music is available in Songs.',
              action: 'View songs',
              onAction: () {
                setState(() => _category = 'Songs');
                context.go('/library');
              },
            ),
          ),
      ],
    );
  }

  Widget _buildTrackList(List<LocalTrack> tracks) {
    if (tracks.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _LibraryMessage(
          icon: Icons.search_off_rounded,
          title: 'No matching songs',
          detail: 'Try another title, artist, or album name.',
          action: 'Clear search',
          onAction: () {
            _searchController.clear();
            setState(() => _query = '');
          },
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(24, 5, 24, 32),
      sliver: SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (context, index) => _TrackTile(track: tracks[index]),
      ),
    );
  }

  Widget _buildCollectionList(
    Map<String, List<LocalTrack>> collections, {
    required bool isAlbum,
  }) {
    final entries = collections.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    if (entries.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _LibraryMessage(
          icon: Icons.search_off_rounded,
          title: 'Nothing found',
          detail:
              'Try another search to find ${isAlbum ? 'an album' : 'an artist'}.',
          action: 'Clear search',
          onAction: () {
            _searchController.clear();
            setState(() => _query = '');
          },
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(24, 5, 24, 32),
      sliver: SliverList.builder(
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          final tracks = entry.value;
          final representative = tracks.first;
          final subtitle = isAlbum
              ? '${representative.artist} · ${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}'
              : '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}';
          return _CollectionTile(
            track: representative,
            title: entry.key,
            subtitle: subtitle,
            icon: isAlbum ? Icons.album_outlined : Icons.person_outline_rounded,
          );
        },
      ),
    );
  }

  Map<String, List<LocalTrack>> _groupTracks(
    List<LocalTrack> tracks,
    String Function(LocalTrack) keyFor,
  ) {
    final groups = <String, List<LocalTrack>>{};
    for (final track in tracks) {
      groups.putIfAbsent(keyFor(track), () => []).add(track);
    }
    return groups;
  }
}

class _LoadingLibrary extends StatelessWidget {
  const _LoadingLibrary();

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        SizedBox(height: 16),
        Text(
          'Looking for your music…',
          style: TextStyle(color: AuraColors.muted),
        ),
      ],
    ),
  );
}

class _PermissionLibrary extends StatelessWidget {
  const _PermissionLibrary({required this.onGrant});
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) => _LibraryMessage(
    icon: Icons.headphones_rounded,
    title: 'Your music belongs here',
    detail:
        'Allow AURA to access audio on this device. Your music stays on your device.',
    action: 'Allow music access',
    onAction: onGrant,
  );
}

class _LibraryMessage extends StatelessWidget {
  const _LibraryMessage({
    required this.icon,
    required this.title,
    required this.detail,
    required this.action,
    required this.onAction,
  });
  final IconData icon;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 56),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 116,
              height: 116,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AuraColors.accent.withValues(alpha: 0.23),
                    AuraColors.accent.withValues(alpha: 0.025),
                  ],
                ),
                border: Border.all(
                  color: AuraColors.highlight.withValues(alpha: 0.1),
                ),
              ),
              child: Icon(icon, size: 40, color: AuraColors.highlight),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 10),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AuraColors.muted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(action),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({required this.track});
  final LocalTrack track;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.025),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        children: [
          _Artwork(path: track.artworkPath, size: 48),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  '${track.artist} · ${track.album}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AuraColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _formatDuration(track.duration),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AuraColors.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CollectionTile extends StatelessWidget {
  const _CollectionTile({
    required this.track,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final LocalTrack track;
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.025),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        children: [
          _Artwork(path: track.artworkPath, size: 48, fallbackIcon: icon),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AuraColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Artwork extends StatelessWidget {
  const _Artwork({
    required this.path,
    required this.size,
    this.fallbackIcon = Icons.music_note_rounded,
  });
  final String? path;
  final double size;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final artwork = path;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: artwork == null || artwork.isEmpty
            ? _ArtworkFallback(icon: fallbackIcon)
            : Image.file(
                File(artwork),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _ArtworkFallback(icon: fallbackIcon),
              ),
      ),
    );
  }
}

class _ArtworkFallback extends StatelessWidget {
  const _ArtworkFallback({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF60437D), Color(0xFF25314E)],
      ),
    ),
    child: Icon(icon, color: Colors.white.withValues(alpha: 0.8)),
  );
}

String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
