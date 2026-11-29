import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/aura_theme.dart';
import 'data/local_music_repository.dart';
import 'data/favorites_controller.dart';
import 'data/playlist_controller.dart';
import 'domain/local_track.dart';
import 'package:permission_handler/permission_handler.dart';
import '../player/audio_playback_controller.dart';
import 'package:just_audio/just_audio.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({this.initialCategory, super.key});

  final String? initialCategory;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _searchController = TextEditingController();
  final _repository = LocalMusicRepository();
  final _favorites = FavoritesController.instance;
  final _playlistController = PlaylistController.instance;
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
    _favorites.addListener(_onFavoritesChanged);
    _playlistController.addListener(_onFavoritesChanged);
    unawaited(_favorites.load());
    unawaited(_playlistController.load());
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
    _favorites.removeListener(_onFavoritesChanged);
    _playlistController.removeListener(_onFavoritesChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onFavoritesChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _toggleFavorite(LocalTrack track) async {
    try {
      await _favorites.toggle(track.id);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update favorites: $error')),
      );
    }
  }

  Future<void> _createPlaylist() async {
    final name = await _playlistNameDialog(title: 'Create playlist');
    if (!mounted || name == null || name.trim().isEmpty) return;
    try {
      await _playlistController.create(name);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the playlist.')),
      );
    }
  }

  Future<void> _renamePlaylist(UserPlaylist playlist) async {
    final name = await _playlistNameDialog(
      title: 'Rename playlist',
      initialValue: playlist.name,
    );
    if (!mounted || name == null || name.trim().isEmpty) return;
    try {
      await _playlistController.rename(playlist.id, name);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not rename the playlist.')),
      );
    }
  }

  Future<String?> _playlistNameDialog({
    required String title,
    String initialValue = '',
  }) async {
    return showDialog<String>(
      context: context,
      builder: (_) =>
          _PlaylistNameDialog(title: title, initialValue: initialValue),
    );
  }

  Future<void> _addToPlaylist(LocalTrack track) async {
    final playlists = _playlistController.playlists;
    if (playlists.isEmpty) {
      await _createPlaylist();
      if (_playlistController.playlists.isEmpty) return;
    }
    if (!mounted) return;
    final selected = await showModalBottomSheet<UserPlaylist>(
      context: context,
      backgroundColor: AuraPalette.of(context).surface,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Add to playlist')),
            for (final playlist in _playlistController.playlists)
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: Text(playlist.name),
                subtitle: Text('${playlist.trackIds.length} songs'),
                onTap: () => Navigator.pop(context, playlist),
              ),
          ],
        ),
      ),
    );
    if (selected != null) {
      await _playlistController.addTrack(selected.id, track.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Added to ${selected.name}')));
    }
  }

  Future<void> _showTrackPicker(
    BuildContext parentContext,
    UserPlaylist playlist,
  ) async {
    final selected = <int>{};
    final candidates = _tracks
        .where((track) => !playlist.trackIds.contains(track.id))
        .toList(growable: false);
    await showModalBottomSheet<void>(
      context: parentContext,
      backgroundColor: AuraPalette.of(parentContext).surface,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add songs to ${playlist.name}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      Text('${selected.length} selected'),
                    ],
                  ),
                ),
                Expanded(
                  child: candidates.isEmpty
                      ? const Center(
                          child: Text('All local songs are in this playlist.'),
                        )
                      : ListView.builder(
                          itemCount: candidates.length,
                          itemBuilder: (context, index) {
                            final track = candidates[index];
                            return CheckboxListTile(
                              value: selected.contains(track.id),
                              onChanged: (value) => setSheetState(() {
                                if (value == true) {
                                  selected.add(track.id);
                                } else {
                                  selected.remove(track.id);
                                }
                              }),
                              title: Text(track.title),
                              subtitle: Text(track.artist),
                              secondary: const Icon(Icons.music_note_rounded),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: selected.isEmpty
                          ? null
                          : () async {
                              for (final trackId in selected) {
                                await _playlistController.addTrack(
                                  playlist.id,
                                  trackId,
                                );
                              }
                              if (context.mounted) Navigator.pop(context);
                            },
                      child: Text('Add ${selected.length} songs'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPlaylist(UserPlaylist playlist) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AuraPalette.of(context).surface,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: AnimatedBuilder(
            animation: _playlistController,
            builder: (context, _) {
              final current = _playlistController.playlists
                  .where((item) => item.id == playlist.id)
                  .firstOrNull;
              if (current == null) return const SizedBox.shrink();
              final byId = {for (final track in _tracks) track.id: track};
              final tracks = current.trackIds
                  .map((id) => byId[id])
                  .whereType<LocalTrack>()
                  .toList(growable: false);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            current.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Add songs',
                          onPressed: () =>
                              _showTrackPicker(sheetContext, current),
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: tracks.isEmpty
                        ? const Center(
                            child: Text('Add songs from your library.'),
                          )
                        : ReorderableListView.builder(
                            itemCount: tracks.length,
                            onReorder: (oldIndex, newIndex) =>
                                _playlistController.reorder(
                                  current.id,
                                  oldIndex,
                                  newIndex,
                                ),
                            itemBuilder: (context, index) {
                              final track = tracks[index];
                              return ListTile(
                                key: ValueKey(track.id),
                                leading: const Icon(Icons.drag_handle_rounded),
                                title: Text(track.title),
                                subtitle: Text(track.artist),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _playTracks(tracks, index);
                                },
                                trailing: IconButton(
                                  tooltip: 'Remove song',
                                  onPressed: () => _playlistController
                                      .removeTrack(current.id, track.id),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                              );
                            },
                          ),
                  ),
                  if (tracks.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _playTracks(tracks, 0);
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play playlist'),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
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

  Future<void> _playTracks(List<LocalTrack> tracks, int index) async {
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

  Future<void> _playNext(LocalTrack track) async {
    try {
      await AudioPlaybackController.instance.playNext(track);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${track.title} to play next')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not queue this track: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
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
    final favoriteTracks = matchingTracks
        .where((track) => _favorites.contains(track.id))
        .toList(growable: false);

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
                              backgroundColor: palette.overlay.withValues(
                                alpha: 0.06,
                              ),
                            ),
                          ),
                        if (_category == 'Playlists')
                          IconButton.filledTonal(
                            tooltip: 'Create playlist',
                            onPressed: _createPlaylist,
                            icon: const Icon(Icons.add_rounded),
                            style: IconButton.styleFrom(
                              backgroundColor: AuraColors.accent.withValues(
                                alpha: 0.18,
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
        else if (_category == 'Folders')
          _buildCollectionList(
            _groupTracks(
              matchingTracks,
              (track) => File(track.path).parent.path,
            ),
            isAlbum: false,
          )
        else if (_category == 'Playlists')
          _buildPlaylistList()
        else if (_category == 'Favorites' && favoriteTracks.isNotEmpty)
          _buildTrackList(favoriteTracks)
        else if (_category == 'Favorites')
          SliverFillRemaining(
            hasScrollBody: false,
            child: _LibraryMessage(
              icon: Icons.favorite_border_rounded,
              title: _query.isEmpty
                  ? 'No favorites yet'
                  : 'No matching favorites',
              detail: _query.isEmpty
                  ? 'Tap the heart beside any song to save it here.'
                  : 'Try another search in your favorite tracks.',
              action: _query.isEmpty ? 'Browse songs' : 'Clear search',
              onAction: () {
                if (_query.isEmpty) {
                  setState(() => _category = 'Songs');
                  context.go('/library');
                } else {
                  _searchController.clear();
                  setState(() => _query = '');
                }
              },
            ),
          )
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
    final player = AudioPlaybackController.instance;
    return StreamBuilder<int?>(
      stream: player.player.currentIndexStream,
      initialData: player.player.currentIndex,
      builder: (context, indexSnapshot) {
        final index = indexSnapshot.data;
        final current =
            index != null && index >= 0 && index < player.trackQueue.length
            ? player.trackQueue[index]
            : null;
        return StreamBuilder<PlayerState>(
          stream: player.player.playerStateStream,
          initialData: player.player.playerState,
          builder: (context, stateSnapshot) => SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 5, 24, 32),
            sliver: SliverList.builder(
              itemCount: tracks.length,
              itemBuilder: (context, index) => _TrackTile(
                track: tracks[index],
                onTap: () => _playTracks(tracks, index),
                isCurrent: tracks[index].id == current?.id,
                isPlaying:
                    stateSnapshot.data?.playing == true &&
                    tracks[index].id == current?.id,
                isFavorite: _favorites.contains(tracks[index].id),
                onToggleFavorite: () => _toggleFavorite(tracks[index]),
                onAddToPlaylist: () => _addToPlaylist(tracks[index]),
                onPlayNext: () => _playNext(tracks[index]),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlaylistList() {
    final playlists = _playlistController.playlists
        .where(
          (playlist) =>
              playlist.name.toLowerCase().contains(_query.trim().toLowerCase()),
        )
        .toList(growable: false);
    if (playlists.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _LibraryMessage(
          icon: _query.isEmpty
              ? Icons.queue_music_rounded
              : Icons.search_off_rounded,
          title: _query.isEmpty
              ? 'Create your first playlist'
              : 'No matching playlists',
          detail: _query.isEmpty
              ? 'Collect the songs you want to hear together.'
              : 'Try another playlist name.',
          action: _query.isEmpty ? 'Create playlist' : 'Clear search',
          onAction: _query.isEmpty
              ? _createPlaylist
              : () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(24, 5, 24, 32),
      sliver: SliverList.builder(
        itemCount: playlists.length,
        itemBuilder: (context, index) {
          final playlist = playlists[index];
          final tracks = playlist.trackIds
              .map((id) => _tracks.where((track) => track.id == id).firstOrNull)
              .whereType<LocalTrack>()
              .toList(growable: false);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AuraPalette.of(
                context,
              ).raisedSurface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AuraColors.accent,
                  child: const Icon(
                    Icons.queue_music_rounded,
                    color: Colors.white,
                  ),
                ),
                title: Text(playlist.name),
                subtitle: Text('${tracks.length} songs'),
                onTap: () => _openPlaylist(playlist),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Play playlist',
                      onPressed: tracks.isEmpty
                          ? null
                          : () => _playTracks(tracks, 0),
                      icon: const Icon(Icons.play_arrow_rounded),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'rename') _renamePlaylist(playlist);
                        if (value == 'delete') {
                          _playlistController.delete(playlist.id);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
            onTap: () => _playTracks(tracks, 0),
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
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        const SizedBox(height: 16),
        Text(
          'Looking for your music…',
          style: TextStyle(color: AuraPalette.of(context).muted),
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
                color: AuraPalette.of(context).muted,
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
  const _TrackTile({
    required this.track,
    required this.onTap,
    required this.isCurrent,
    required this.isPlaying,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onAddToPlaylist,
    required this.onPlayNext,
  });
  final LocalTrack track;
  final VoidCallback onTap;
  final bool isCurrent;
  final bool isPlaying;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onPlayNext;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Material(
      color: isCurrent
          ? AuraColors.accent.withValues(alpha: 0.13)
          : AuraPalette.of(context).overlay.withValues(
              alpha: Theme.of(context).brightness == Brightness.dark
                  ? 0.025
                  : 0.035,
            ),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            padding: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isCurrent
                    ? AuraColors.highlight.withValues(alpha: 0.38)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Hero(
                  tag: 'artwork-${track.id}',
                  child: _Artwork(path: track.artworkPath, size: 48),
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
                          color: isCurrent ? AuraColors.highlight : null,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${track.artist} · ${track.album}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AuraPalette.of(context).muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (isCurrent)
                  _NowPlayingIndicator(isPlaying: isPlaying)
                else
                  Text(
                    _formatDuration(track.duration),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AuraPalette.of(context).muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                IconButton(
                  tooltip: isFavorite
                      ? 'Remove from favorites'
                      : 'Add to favorites',
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleFavorite,
                  icon: Icon(
                    isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 20,
                  ),
                  color: isFavorite
                      ? AuraColors.highlight
                      : AuraPalette.of(context).muted,
                ),
                PopupMenuButton<String>(
                  tooltip: 'More song actions',
                  onSelected: (action) {
                    if (action == 'play_next') onPlayNext();
                    if (action == 'playlist') onAddToPlaylist();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'play_next',
                      child: ListTile(
                        leading: Icon(Icons.playlist_play_rounded),
                        title: Text('Play next'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'playlist',
                      child: ListTile(
                        leading: Icon(Icons.playlist_add_rounded),
                        title: Text('Add to playlist'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _NowPlayingIndicator extends StatefulWidget {
  const _NowPlayingIndicator({required this.isPlaying});

  final bool isPlaying;

  @override
  State<_NowPlayingIndicator> createState() => _NowPlayingIndicatorState();
}

class _NowPlayingIndicatorState extends State<_NowPlayingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isPlaying) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _NowPlayingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying == oldWidget.isPlaying) return;
    if (widget.isPlaying) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 24,
    height: 24,
    child: widget.isPlaying
        ? AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(3, (index) {
                final wave =
                    (0.5 +
                            0.5 *
                                math.sin(
                                  (_controller.value * 2 * math.pi) +
                                      (index * 1.7),
                                ))
                        .clamp(0.0, 1.0);
                return Container(
                  width: 3,
                  height: 5 + (wave * 15),
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    color: AuraColors.highlight,
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: [
                      BoxShadow(
                        color: AuraColors.accent.withValues(alpha: 0.45),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                );
              }),
            ),
          )
        : Icon(Icons.pause_rounded, size: 18, color: AuraColors.highlight),
  );
}

class _CollectionTile extends StatelessWidget {
  const _CollectionTile({
    required this.track,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });
  final LocalTrack track;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Material(
      color: AuraPalette.of(context).overlay.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? 0.025 : 0.035,
      ),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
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
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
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

class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog({required this.title, required this.initialValue});

  final String title;
  final String initialValue;

  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 40,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(hintText: 'Playlist name'),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
