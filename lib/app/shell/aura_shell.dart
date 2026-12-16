import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:just_audio/just_audio.dart';

import '../../features/player/audio_playback_controller.dart';
import '../../features/library/domain/local_track.dart';
import '../theme/aura_background.dart';
import '../theme/aura_theme.dart';

class AuraShell extends StatelessWidget {
  const AuraShell({required this.child, super.key});

  final Widget child;

  static const _destinations = [
    (label: 'Home', icon: HugeIcon(icon: HugeIcons.strokeRoundedHome05), path: '/home'),
    (label: 'Video', icon: HugeIcon(icon: HugeIcons.strokeRoundedPlaySquare), path: '/discover'),
    (label: 'Playlists', icon: HugeIcon(icon: HugeIcons.strokeRoundedPlaylist01), path: '/library'),
    (label: 'You', icon: HugeIcon(icon: HugeIcons.strokeRoundedUser02), path: '/profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final selected = _destinations
        .indexWhere((item) => item.path == location)
        .clamp(0, 3)
        .toInt();
    return Scaffold(
      body: AuraBackground(child: SafeArea(bottom: false, child: child)),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _MiniPlayer(),
          NavigationBar(
            selectedIndex: selected,
            onDestinationSelected: (index) =>
                context.go(_destinations[index].path),
            destinations: [
              for (final item in _destinations)
                NavigationDestination(icon: item.icon, label: item.label),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer();

  @override
  Widget build(BuildContext context) {
    final playback = AudioPlaybackController.instance;
    final palette = AuraPalette.of(context);
    return StreamBuilder<List<LocalTrack>>(
      stream: playback.trackQueueStream,
      initialData: playback.trackQueue,
      builder: (context, queueSnapshot) => StreamBuilder<int?>(
        stream: playback.player.currentIndexStream,
        initialData:
            playback.player.currentIndex ?? playback.selectedTrackIndex,
        builder: (context, indexSnapshot) {
          final queue = queueSnapshot.data ?? playback.trackQueue;
          final index = playback.selectedTrackIndex ?? indexSnapshot.data;
          if (index == null || index < 0 || index >= queue.length) {
            return const SizedBox.shrink();
          }
          final track = queue[index];
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Material(
              color: palette.raisedSurface.withValues(alpha: 0.98),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: () => context.push('/now-playing'),
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 62,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: StreamBuilder<Duration>(
                          stream: playback.player.positionStream,
                          initialData: playback.player.position,
                          builder: (context, positionSnapshot) {
                            final duration = playback.player.duration;
                            final progress =
                                duration == null || duration.inMilliseconds == 0
                                ? 0.0
                                : (positionSnapshot.data!.inMilliseconds /
                                          duration.inMilliseconds)
                                      .clamp(0.0, 1.0);
                            return Align(
                              alignment: Alignment.bottomLeft,
                              child: FractionallySizedBox(
                                widthFactor: progress,
                                child: Container(
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: AuraColors.highlight,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            _MiniArtwork(path: track.artworkPath),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 2),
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
                            StreamBuilder<PlayerState>(
                              stream: playback.player.playerStateStream,
                              initialData: playback.player.playerState,
                              builder: (context, state) => IconButton(
                                tooltip: state.data?.playing == true
                                    ? 'Pause'
                                    : 'Play',
                                onPressed: playback.togglePlayback,
                                // icon: Icon(
                                //   state.data?.playing == true
                                //       ? Icons.pause_rounded
                                //       : Icons.play_arrow_rounded,
                                icon: HugeIcon(
                                  icon: state.data?.playing == true
                                      ? HugeIcons.strokeRoundedPause
                                      : HugeIcons.strokeRoundedPlay,
                                  size: 28,
                                ),
                                color: AuraColors.highlight,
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
        },
      ),
    );
  }
}

class _MiniArtwork extends StatelessWidget {
  const _MiniArtwork({required this.path});

  final String? path;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(9),
    child: SizedBox(
      width: 42,
      height: 42,
      child: path == null || path!.isEmpty
          ? ColoredBox(
              color: AuraPalette.of(context).surface,
              child: Icon(
                Icons.music_note_rounded,
                color: AuraPalette.of(context).muted,
              ),
            )
          : Image.file(
              File(path!),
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
  );
}
