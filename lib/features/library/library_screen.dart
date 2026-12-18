import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:aura/data/app_provider.dart';
import 'package:aura/features/artists/artists_manager_screen.dart';
import 'package:aura/features/artists/data/artist_repository.dart';
import 'package:aura/features/artists/domain/artist.dart';
import 'package:aura/shared/widgets/aura_wordmark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../app/theme/aura_theme.dart';
import 'data/local_music_repository.dart';
import 'data/favorites_controller.dart';
import 'data/playlist_controller.dart';
import 'domain/local_track.dart';
import 'package:permission_handler/permission_handler.dart';
import '../player/audio_playback_controller.dart';
import 'package:just_audio/just_audio.dart';
import '../library/widget/persisterHeaderWidget.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({this.initialCategory, super.key});

  final String? initialCategory;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _repository = LocalMusicRepository();
  final _favorites = FavoritesController.instance;
  final _playlistController = PlaylistController.instance;
  late String _category;
  bool _permissionChecked = false;
  bool _hasPermission = false;
  String? _permissionError;
  // List<LocalTrack> _tracks = const [];
  static const double _libraryHeaderExtent = 150;

  static const _categories = [
    'Songs',
    'Albums',
    'Artists',
    'Playlists',
    'Favorites',
    'Folders',
  ];
  // Adapte cette ligne à ta façon d'obtenir la Database sqflite existante
  late final ArtistRepository _artistRepository = ArtistRepository();
  List<LocalTrack> get _currentTracks =>
      ref.read(musicListProvider).value ?? const <LocalTrack>[];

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
    super.dispose();
  }

  //--------------------[FAVORY BLOCK]--------------------------------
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

  //--------------------[PLAY LIST BLOCK]--------------------------------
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
    final candidates = _currentTracks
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
              final byId = {
                for (final track in _currentTracks) track.id: track,
              };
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

  //--------------------[PERMISSION BLOCK]--------------------------------
  Future<void> _checkExistingPermission() async {
    try {
      final granted = await _repository.hasLibraryPermission();
      if (!mounted) return;
      setState(() {
        _permissionChecked = true;
        _hasPermission = granted;
        // _loading = granted; // <-- le correctif : pas de loading sans permission
      });
      // if (granted) await _scan();
    } catch (e, s) {
      debugPrint('AURA permission check failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _permissionChecked = true;
        _permissionError = 'AURA could not check access to your music library.\n$e';
      });
    }
  }

  Future<void> _requestAccess() async {
    setState(() {
      // _loading = true;
      _permissionError = null;
    });
    try {
      final granted = await _repository.requestLibraryPermission();
      if (!mounted) return;
      setState(() {
        _permissionChecked = true;
        _hasPermission = granted;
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
        _permissionError = 'AURA could not access your music.\n$e';
      });
    }
  }

  Future<void> _scan() async {
    try {
      // Actualiser les profils d'artistes.
      try {
        // final directory = ref.watch(artistDirectoryProvider).value ?? ArtistDirectory.empty;
        // final directory = await _artistRepository.directory();

        if (!mounted) return;

        ref.invalidate(artistDirectoryProvider);
      } catch (e, s) {
        debugPrint('AURA artist profiles failed: $e\n$s');
      }

      if (!mounted) return;

      // Relancer le chargement des pistes via Riverpod.
      ref.invalidate(musicListProvider);
    } catch (e, s) {
      debugPrint('AURA scan failed: $e\n$s');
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

  //------------------ IL YA BUGGGGG ICIIIII !!!!!!!!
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

  String normalizeArtist(String artist) {
    return artist.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }

  Future<void> _openArtistsManager() async {
    final names = _currentTracks.map((track) => track.artist).toSet().toList();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtistsManagerScreen(
          repository: _artistRepository,
          detectedNames: names,
        ),
      ),
    );
    if (!mounted) return;

    try {
      // final directory = await _artistRepository.directory();
      if (!mounted) return;
      // setState(() => _directory = directory);
      ref.invalidate(artistDirectoryProvider);
    } catch (e, s) {
      debugPrint('AURA reload artist profiles failed: $e\n$s');
    }
    await _scan();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;

    final musicAsync = ref.watch(musicListProvider);
    final matchingTracks = musicAsync.asData?.value ?? const <LocalTrack>[];
    final directory =
        ref.watch(artistDirectoryProvider).value ?? ArtistDirectory.empty;

    final albums = _groupTracks(matchingTracks, (track) => track.album);
    final artists = _groupTracks(
      matchingTracks,
      (track) => directory.canonicalName(track.artist),
    );
    final favoriteTracks = matchingTracks
        .where((track) => _favorites.contains(track.id))
        .toList(growable: false);

    return CustomScrollView(
      slivers: [
        SliverPersistentHeader(
          pinned: true,
          delegate: PinnedLibraryHeaderDelegate(
            extent: _libraryHeaderExtent,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 30 : 14,
                    10,
                    wide ? 30 : 14,
                    5,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const AuraWordmark(),
                          const Spacer(),
                          if (_hasPermission) ...[
                            IconButton.filledTonal(
                              tooltip: 'Gérer les artistes',
                              onPressed: _openArtistsManager,
                              icon: const Icon(Icons.people_alt_rounded),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.06,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Rescan music library',
                              onPressed: musicAsync.isLoading ? null : _scan,
                              icon: const Icon(Icons.refresh_rounded),
                              style: IconButton.styleFrom(
                                backgroundColor: palette.overlay.withValues(
                                  alpha: 0.06,
                                ),
                              ),
                            ),
                          ],
                          IconButton.filledTonal(
                            tooltip: 'Search library',
                            onPressed: () => context.push(
                              '/library/search',
                              extra: _currentTracks,
                            ),
                            icon: const Icon(Icons.search_rounded),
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
                      const SizedBox(height: 17),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final category in _categories) ...[
                              if (category != _categories.first)
                                const SizedBox(width: 8),
                              _AuraChoiceChip(
                                label: category,
                                selected: _category == category,
                                onTap: () {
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
        ),

        if (!_permissionChecked)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _LoadingLibrary(),
          )
        else if (!_hasPermission)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _PermissionLibrary(onGrant: _requestAccess),
          )
        else if (musicAsync.isLoading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _LoadingLibrary(),
          )
        else if (musicAsync.hasError)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _LibraryMessage(
              icon: Icons.music_off_rounded,
              title: 'Music could not load',
              detail: '${musicAsync.error}',
              action: 'Try again',
              onAction: _scan,
            ),
          )
        else if (matchingTracks.isEmpty)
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
              title: 'No favorites yet',
              detail: 'Tap the heart beside any song to save it here.',
              action: 'Browse songs',
              onAction: () {
                setState(() {
                  _category = 'Songs';
                });
                context.go('/library');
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
              title: 'Your $_category will appear here',
              detail: _category == 'Favorites'
                  ? 'Save tracks as favorites while listening. Your device music is available in Songs.'
                  : 'This collection is not available yet. Your device music is available in Songs.',
              action: 'View songs',
              onAction: () {
                setState(() {
                  _category = 'Songs';
                });
                context.go('/library');
              },
            ),
          ),
      ],
    );
  }

  // --------------------- [ LIST MUSIC BLOCK ] --------------------------------
  Widget _buildTrackList(List<LocalTrack> tracks) {
    final directory = 
        ref.watch(artistDirectoryProvider).value ?? ArtistDirectory.empty;

    if (tracks.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _LibraryMessage(
          icon: Icons.music_off_rounded,
          title: 'No songs available',
          detail: 'Your local music will appear here after scanning.',
          action: 'Scan library',
          onAction: () {
            _scan();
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
            padding: const EdgeInsets.fromLTRB(10, 5, 10, 10),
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
                artistPhoto: directory.match(tracks[index].artist)?.photoPath,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlaylistList() {
    final playlists = _playlistController.playlists;
    if (playlists.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _LibraryMessage(
          icon: Icons.queue_music_rounded,
          title: 'Create your first playlist',
          detail: 'Collect the songs you want to hear together.',
          action: 'Create playlist',
          onAction: _createPlaylist,
        ),
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1000
        ? 4
        : width >= 680
        ? 3
        : 2;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(24, 5, 24, 32),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 0.95,
        ),
        itemCount: playlists.length,
        itemBuilder: (context, index) {
          final playlist = playlists[index];
          final tracks = playlist.trackIds
              .map(
                (id) =>
                    _currentTracks.where((track) => track.id == id).firstOrNull,
              )
              .whereType<LocalTrack>()
              .toList(growable: false);
          return _PlaylistCard(
            playlist: playlist,
            tracks: tracks,
            onTap: () => _openPlaylist(playlist),
            onPlay: tracks.isEmpty ? null : () => _playTracks(tracks, 0),
            onMenuAction: (value) {
              if (value == 'rename') _renamePlaylist(playlist);
              if (value == 'delete') _playlistController.delete(playlist.id);
            },
          );
        },
      ),
    );
  }

  Widget _buildCollectionList(
    Map<String, List<LocalTrack>> collections, {
    required bool isAlbum,
  }) {
    final directory =
        ref.watch(artistDirectoryProvider).value ?? ArtistDirectory.empty;
    final entries = collections.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    if (entries.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _LibraryMessage(
          icon: Icons.album_outlined,
          title: 'No ${isAlbum ? 'albums' : 'artists'} found',
          detail: 'Your music library does not contain this collection yet.',
          action: 'View songs',
          onAction: () {
            setState(() {
              _category = 'Songs';
            });
            context.go('/library');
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
          final count =
              '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}';
          return _CollectionTile(
            imagePath: isAlbum
                ? representative.artworkPath
                : directory.photoFor(entry.key),
            title: entry.key,
            subtitle: isAlbum ? '${representative.artist} · $count' : count,
            icon: isAlbum ? const HugeIcon(icon: HugeIcons.strokeRoundedAlbum) : const HugeIcon(icon: HugeIcons.strokeRoundedUser),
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
    this.artistPhoto,
  });
  final LocalTrack track;
  final VoidCallback onTap;
  final bool isCurrent;
  final bool isPlaying;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onPlayNext;
  final String? artistPhoto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Material(
      color: isCurrent
          ? AuraColors.accent.withValues(alpha: 0.13)
          : AuraPalette.of(context).overlay.withValues(
              alpha: Theme.of(context).brightness == Brightness.dark
                  ? 0.005
                  : 0.035,
            ),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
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
                  child: _Artwork(
                    path: track.artworkPath ?? artistPhoto,
                    size: 48,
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
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900), // garde ta valeur
    );
    if (widget.isPlaying) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _NowPlayingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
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
    required this.imagePath,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final String? imagePath;
  final String title;
  final String subtitle;
  final Widget icon;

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
          _Artwork(path: imagePath, size: 48, fallbackIcon: icon),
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
    this.fallbackIcon = const HugeIcon(icon: HugeIcons.strokeRoundedMusic3),
  });
  final String? path;
  final double size;
  final Widget fallbackIcon;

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

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({
    required this.playlist,
    required this.tracks,
    required this.onTap,
    required this.onPlay,
    required this.onMenuAction,
  });

  final UserPlaylist playlist;
  final List<LocalTrack> tracks;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final ValueChanged<String> onMenuAction;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    return Material(
      color: palette.raisedSurface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _PlaylistCover(tracks: tracks),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.05),
                    Colors.black.withValues(alpha: 0.12),
                    Colors.black.withValues(alpha: 0.86),
                  ],
                  stops: const [0, 0.42, 1],
                ),
              ),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: PopupMenuButton<String>(
                tooltip: 'Playlist options',
                color: palette.raisedSurface,
                iconColor: Colors.white,
                onSelected: onMenuAction,
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
            Positioned(
              left: 14,
              right: 10,
              bottom: 12,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          playlist.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 8),
                                ],
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${tracks.length} songs',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Colors.white.withValues(alpha: 0.76),
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Play playlist',
                    onPressed: onPlay,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistCover extends StatelessWidget {
  const _PlaylistCover({required this.tracks});

  final List<LocalTrack> tracks;

  @override
  Widget build(BuildContext context) {
    final covers = tracks
        .where((track) => track.artworkPath?.isNotEmpty == true)
        .take(4)
        .toList(growable: false);
    if (covers.isEmpty) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF303440), Color(0xFF151820)],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.queue_music_rounded,
            size: 58,
            color: Color(0xFFBBC1D4),
          ),
        ),
      );
    }
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
      ),
      itemCount: covers.length,
      itemBuilder: (context, index) => Image.file(
        File(covers[index].artworkPath!),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF252833)),
      ),
    );
  }
}

class _ArtworkFallback extends StatelessWidget {
  const _ArtworkFallback({required this.icon});
  final Widget icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.fromARGB(0, 37, 40, 51), Color.fromARGB(0, 23, 26, 35)],
      ),
    ),
    child: icon
    // child: Icon(icon, color: const Color(0xFFBBC1D4)),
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

// ------------------------[ AURA CHOICE CHIP] ---------------------
class _AuraChoiceChip extends StatelessWidget {
  const _AuraChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: selected
            ? AuraColors.accent.withValues(alpha: 0.22)
            : palette.raisedSurface.withValues(alpha: 0.5),
        border: Border.all(
          color: selected
              ? AuraColors.highlight.withValues(alpha: 0.85)
              : palette.border,
          width: selected ? 1.4 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: AuraColors.highlight.withValues(alpha: 0.25),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          splashColor: AuraColors.highlight.withValues(alpha: 0.12),
          highlightColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              style: Theme.of(context).textTheme.labelLarge!.copyWith(
                color: selected ? AuraColors.highlight : palette.muted,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.2,
              ),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}
