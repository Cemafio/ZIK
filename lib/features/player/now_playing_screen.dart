import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:aura/features/equaliseur/equaliseur_screen.dart';
import 'package:aura/shared/widgets/disk.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:just_audio/just_audio.dart';

import '../../app/theme/aura_theme.dart';
import '../../app/aura_preferences_controller.dart';
import '../library/domain/local_track.dart';
import '../library/data/favorites_controller.dart';
import 'audio_playback_controller.dart';

class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final playback = AudioPlaybackController.instance;
    final palette = AuraPalette.of(context);
    return StreamBuilder<int?>(
      stream: playback.player.currentIndexStream,
      initialData: playback.player.currentIndex,
      builder: (context, snapshot) {
        final index = snapshot.data ?? 0;
        if (playback.trackQueue.isEmpty ||
            index >= playback.trackQueue.length) {
          return Scaffold(
            backgroundColor: palette.background,
            body: const Center(child: Text('Nothing is playing yet')),
          );
        }
        final track = playback.trackQueue[index];
        return _PlayerView(track: track, playback: playback);
      },
    );
  }
}

class _PlayerView extends StatelessWidget {
  const _PlayerView({required this.track, required this.playback});

  final LocalTrack track;
  final AudioPlaybackController playback;

  @override
  Widget build(BuildContext context) {
    final favorites = FavoritesController.instance;
    unawaited(favorites.load());
    final palette = AuraPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // final screen = MediaQuery.sizeOf(context);
    // final artworkSize = (screen.width - 56).clamp(220.0, 420.0);
    return Scaffold(
      backgroundColor: palette.background,
      body: GestureDetector(
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) > 450 && context.canPop()) {
            context.pop();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (AuraPreferencesController.instance.backgroundImagePath
                case final backgroundPath?)
              Positioned.fill(
                child: Opacity(
                  opacity: AuraPreferencesController.instance.backgroundOpacity,
                  child: Image.file(
                    File(backgroundPath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            if (track.artworkPath case final path? when path.isNotEmpty)
              Positioned.fill(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                  child: Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      palette.background.withValues(
                        alpha: isDark ? 0.82 : 0.76,
                      ),
                      palette.background.withValues(alpha: isDark ? 0.95 : 0.9),
                      palette.background,
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  Hero(
                    tag: 'artwork-${track.id}',
                    child: StreamBuilder<PlayerState>(
                      stream: playback.player.playerStateStream,
                      initialData: playback.player.playerState,
                      builder: (context, state) {
                        final isPlaying = state.data?.playing ?? false;
                        return VinylDisc(
                          playing: isPlaying,
                          artworkPath: track.artworkPath,
                          size: 300,
                          labelColor: AuraColors.accent,
                        );
                      },
                    ),
                  ),
                  const Spacer(flex: 2),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(fontSize: 28),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodyLarge
                                        ?.copyWith(color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            AnimatedBuilder(
                              animation: favorites,
                              builder: (context, _) {
                                final isFavorite = favorites.contains(track.id);
                                return IconButton.filledTonal(
                                  tooltip: isFavorite
                                      ? 'Remove from favorites'
                                      : 'Add to favorites',
                                  onPressed: () => favorites.toggle(track.id),
                                  style: IconButton.styleFrom(
                                    foregroundColor: isFavorite
                                        ? AuraColors.highlight
                                        : palette.muted,
                                    backgroundColor: palette.overlay.withValues(
                                      alpha: 0.06,
                                    ),
                                  ),
                                  icon: Icon(
                                    isFavorite
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _ProgressControl(playback: playback),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            StreamBuilder<bool>(
                              stream: playback.shuffleStream,
                              initialData: playback.isShuffled,
                              builder: (context, state) => IconButton(
                                tooltip: 'Shuffle',
                                color: state.data == true
                                    ? AuraColors.highlight
                                    : palette.muted,
                                onPressed: playback.toggleShuffle,
                                icon: const HugeIcon(
                                  icon: HugeIcons.strokeRoundedShuffle,
                                  size: 28,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Previous track',
                              onPressed: playback.skipToPrevious,
                              icon: const HugeIcon(
                                icon: HugeIcons.strokeRoundedPrevious,
                                size: 28,
                              ),
                              iconSize: 38,
                            ),

                            StreamBuilder<PlayerState>(
                              stream: playback.player.playerStateStream,
                              initialData: playback.player.playerState,

                              builder: (context, state) {
                                final isPlaying = state.data?.playing ?? false;
                                final isLoading =
                                    state.data?.processingState ==
                                    ProcessingState.loading;
                                return IconButton(
                                  onPressed: playback.togglePlayback,
                                  icon: isLoading
                                      ? const Center(
                                          child: SizedBox(
                                            width: 23,
                                            height: 23,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        )
                                      : HugeIcon(
                                          icon: isPlaying
                                              ? HugeIcons.strokeRoundedPause
                                              : HugeIcons.strokeRoundedPlay,
                                          size: 50,
                                        ),

                                  // ),
                                );
                              },
                            ),

                            IconButton(
                              tooltip: 'Next track',
                              onPressed: playback.skipToNext,
                              icon: const HugeIcon(
                                icon: HugeIcons.strokeRoundedNext,
                                size: 28,
                              ),
                              iconSize: 38,
                            ),
                            StreamBuilder<LoopMode>(
                              stream: playback.player.loopModeStream,
                              initialData: playback.player.loopMode,
                              builder: (context, state) {
                                final mode = state.data ?? LoopMode.off;
                                return IconButton(
                                  tooltip: 'Repeat',
                                  color: mode == LoopMode.off
                                      ? palette.muted
                                      : AuraColors.highlight,
                                  onPressed: playback.cycleRepeatMode,
                                  icon: HugeIcon(
                                    icon: mode == LoopMode.one
                                        ? HugeIcons.strokeRoundedRepeatOne01
                                        : HugeIcons.strokeRoundedRepeat,
                                    size: 28,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Close player',
                          onPressed: () => context.pop(),
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedArrowDown01,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          // width: 150,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surface.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: palette.border),
                          ),
                          child: Row(
                            children: [
                              const HugeIcon(
                                icon: HugeIcons.strokeRoundedAppleMusic,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                "Parole",
                                style: TextStyle(
                                  color: palette.muted,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const EqualizerScreen(),
                              ),
                            );
                          },
                          child: Container(
                            // width: 150,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surface.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                const HugeIcon(
                                  icon: HugeIcons.strokeRoundedSlidersVertical,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  "Equalizer",
                                  style: TextStyle(
                                    color: palette.muted,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // HugeIcons.strokeRoundedSlidersVertical
                        const Spacer(),
                        IconButton(
                          tooltip: 'Playback queue',
                          onPressed: () => _showQueue(context),
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedListMusic,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AuraPalette.of(context).surface,
      isScrollControlled: true,
      builder: (context) => _PlaybackQueueSheet(playback: playback),
    );
  }
}

class _PlaybackQueueSheet extends StatefulWidget {
  const _PlaybackQueueSheet({required this.playback});

  final AudioPlaybackController playback;

  @override
  State<_PlaybackQueueSheet> createState() => _PlaybackQueueSheetState();
}

class _PlaybackQueueSheetState extends State<_PlaybackQueueSheet> {
  final _scrollController = ScrollController();
  int? _lastScrolledIndex;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollCurrentTrackIntoView(int? index) {
    if (index == null || index == _lastScrolledIndex) return;
    _lastScrolledIndex = index;
    _animateToQueueIndex(index);
  }

  void _animateToQueueIndex(int index, [int attempt = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_scrollController.hasClients ||
          !_scrollController.position.hasContentDimensions) {
        if (attempt < 4) _animateToQueueIndex(index, attempt + 1);
        return;
      }
      const rowExtent = 88.0;
      final position = _scrollController.position;
      final target = (index * rowExtent) - (position.viewportDimension * 0.42);
      _scrollController.animateTo(
        target.clamp(0.0, position.maxScrollExtent),
        duration: const Duration(milliseconds: 440),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: StreamBuilder<List<LocalTrack>>(
        stream: widget.playback.trackQueueStream,
        initialData: widget.playback.trackQueue,
        builder: (context, queueSnapshot) => StreamBuilder<int?>(
          stream: widget.playback.player.currentIndexStream,
          initialData: widget.playback.player.currentIndex,
          builder: (context, indexSnapshot) {
            final queue = queueSnapshot.data ?? const <LocalTrack>[];
            final currentIndex = indexSnapshot.data;
            _scrollCurrentTrackIntoView(currentIndex);
            return Column(
              children: [
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Playback queue',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton(
                        onPressed: widget.playback.clearUpcoming,
                        child: const Text('Clear upcoming'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: queue.isEmpty
                      ? Center(
                          child: Text(
                            'The queue is empty',
                            style: TextStyle(
                              color: AuraPalette.of(context).muted,
                            ),
                          ),
                        )
                      : ReorderableListView.builder(
                          scrollController: _scrollController,
                          buildDefaultDragHandles: false,
                          itemExtent: 88,
                          padding: const EdgeInsets.fromLTRB(8, 2, 8, 12),
                          itemCount: queue.length,
                          onReorder: widget.playback.moveQueueItem,
                          itemBuilder: (context, index) {
                            final item = queue[index];
                            final selected = index == currentIndex;
                            final palette = AuraPalette.of(context);
                            return Padding(
                              key: ValueKey(item.id),
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Material(
                                color: selected
                                    ? AuraColors.accent.withValues(alpha: 0.14)
                                    : palette.raisedSurface,
                                borderRadius: BorderRadius.circular(15),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(15),
                                  onTap: () {
                                    widget.playback.player.seek(
                                      Duration.zero,
                                      index: index,
                                    );
                                    Navigator.pop(context);
                                  },
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(15),
                                      border: Border.all(
                                        color: selected
                                            ? AuraColors.highlight.withValues(
                                                alpha: 0.28,
                                              )
                                            : palette.border,
                                      ),
                                    ),
                                    child: ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 11,
                                          ),
                                      leading: _QueueArtwork(
                                        path: item.artworkPath,
                                        isCurrent: selected,
                                      ),
                                      title: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        selected
                                            ? '${item.artist} · Now playing'
                                            : item.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: palette.muted),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (!selected)
                                            IconButton(
                                              tooltip: 'Remove from queue',
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: () => widget.playback
                                                  .removeQueueIndex(index),
                                              icon: const Icon(
                                                Icons.close_rounded,
                                              ),
                                            ),
                                          ReorderableDragStartListener(
                                            index: index,
                                            child: SizedBox(
                                              width: 36,
                                              height: 48,
                                              child: Icon(
                                                Icons.drag_handle_rounded,
                                                color: selected
                                                    ? AuraColors.highlight
                                                    : palette.muted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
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

class _QueueArtwork extends StatelessWidget {
  const _QueueArtwork({required this.path, required this.isCurrent});

  final String? path;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final artwork = path;
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: 44,
        height: 44,
        child: artwork == null || artwork.isEmpty
            ? ColoredBox(
                color: isCurrent
                    ? AuraColors.accent.withValues(alpha: 0.2)
                    : palette.surface,
                child: Icon(
                  isCurrent
                      ? Icons.graphic_eq_rounded
                      : Icons.music_note_rounded,
                  color: isCurrent ? AuraColors.highlight : palette.muted,
                  size: 21,
                ),
              )
            : Image.file(
                File(artwork),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: palette.surface,
                  child: Icon(
                    Icons.music_note_rounded,
                    color: palette.muted,
                    size: 21,
                  ),
                ),
              ),
      ),
    );
  }
}

class _ProgressControl extends StatelessWidget {
  const _ProgressControl({required this.playback});

  final AudioPlaybackController playback;

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
    stream: playback.player.positionStream,
    initialData: playback.player.position,
    builder: (context, positionSnapshot) => StreamBuilder<Duration?>(
      stream: playback.player.durationStream,
      initialData: playback.player.duration,
      builder: (context, durationSnapshot) {
        final duration = durationSnapshot.data ?? Duration.zero;
        final max = duration.inMilliseconds.toDouble().clamp(
          1.0,
          double.infinity,
        );
        final position = (positionSnapshot.data ?? Duration.zero).inMilliseconds
            .toDouble()
            .clamp(0.0, max);
        return Column(
          children: [
            Slider(
              min: 0,
              max: max,
              value: position,
              onChanged: (value) =>
                  playback.seek(Duration(milliseconds: value.round())),
              activeColor: AuraColors.highlight,
              inactiveColor: AuraPalette.of(
                context,
              ).border.withValues(alpha: 0.72),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _time(positionSnapshot.data ?? Duration.zero),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AuraPalette.of(context).muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    _time(duration),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AuraPalette.of(context).muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

String _time(Duration value) {
  final minutes = value.inMinutes.remainder(60).toString();
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

// class _ArtworkFallback extends StatelessWidget {
//   const _ArtworkFallback();

//   @override
//   Widget build(BuildContext context) {
//     final isDark = Theme.of(context).brightness == Brightness.dark;
//     final palette = AuraPalette.of(context);
//     return DecoratedBox(
//       decoration: BoxDecoration(
//         gradient: LinearGradient(
//           colors: isDark
//               ? [AuraColors.surface, AuraColors.secondary, AuraColors.accent]
//               : [
//                   const Color(0xFFE8DDF7),
//                   palette.raisedSurface,
//                   const Color(0xFFDCE3F6),
//                 ],
//           begin: Alignment.topLeft,
//           end: Alignment.bottomRight,
//         ),
//       ),
//       child: Center(
//         child: Icon(
//           Icons.graphic_eq_rounded,
//           size: 72,
//           color: isDark ? Colors.white70 : AuraColors.accent,
//         ),
//       ),
//     );
//   }
// }
