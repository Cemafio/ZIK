import 'dart:io';

import 'package:aura/features/video/local_video.dart';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme/aura_theme.dart';

/// Lecteur vidéo (video_player + chewie), avec les couleurs d'Aura.
/// Enchaîne automatiquement sur la vidéo suivante de la liste.
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.videos,
    required this.index,
  });

  final List<LocalVideo> videos;
  final int index;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  late int _index;
  bool _loading = true;
  bool _advancing = false;
  String? _error;

  LocalVideo get _current => widget.videos[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.index;
    _open(_index);
  }

  @override
  void dispose() {
    _chewie?.dispose();
    _video?.removeListener(_onTick);
    _video?.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  Future<void> _open(int index) async {
    final oldChewie = _chewie;
    final oldVideo = _video;
    oldVideo?.removeListener(_onTick);

    setState(() {
      _index = index;
      _loading = true;
      _error = null;
      _advancing = false;
      _chewie = null;
      _video = null;
    });

    // Let the tree rebuild before releasing the old controllers, otherwise
    // Chewie would read a controller that is already disposed.
    await WidgetsBinding.instance.endOfFrame;
    oldChewie?.dispose();
    await oldVideo?.dispose();

    final controller = VideoPlayerController.file(File(widget.videos[index].path));
    try {
      await controller.initialize();
    } catch (e, s) {
      debugPrint('Video playback failed: $e\n$s');
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'This video could not be played.\nThe format may not be supported.';
      });
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    controller.addListener(_onTick);
    final chewie = ChewieController(
      videoPlayerController: controller,
      autoPlay: true,
      allowFullScreen: true,
      allowMuting: true,
      aspectRatio: controller.value.aspectRatio,
      deviceOrientationsAfterFullScreen: [DeviceOrientation.portraitUp],
      materialProgressColors: ChewieProgressColors(
        playedColor: AuraColors.highlight,
        handleColor: AuraColors.highlight,
        bufferedColor: Colors.white38,
        backgroundColor: Colors.white24,
      ),
    );
    setState(() {
      _video = controller;
      _chewie = chewie;
      _loading = false;
    });
  }

  void _onTick() {
    final video = _video;
    if (video == null || _advancing) return;
    if (video.value.isCompleted && _index < widget.videos.length - 1) {
      _advancing = true;
      _open(_index + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPrevious = _index > 0;
    final hasNext = _index < widget.videos.length - 1;
    final theme = Theme.of(context);
    final tonal = IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: 0.08),
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white30,
    );
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _current.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '${_index + 1} of ${widget.videos.length}',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white60),
            ),
          ],
        ),
        actions: [
          IconButton.filledTonal(
            tooltip: 'Previous',
            onPressed: hasPrevious && !_loading ? () => _open(_index - 1) : null,
            icon: const Icon(Icons.skip_previous_rounded),
            style: tonal,
          ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: 'Next',
            onPressed: hasNext && !_loading ? () => _open(_index + 1) : null,
            icon: const Icon(Icons.skip_next_rounded),
            style: tonal,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: _loading
            ? CircularProgressIndicator(color: AuraColors.highlight)
            : _error != null
            ? Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.videocam_off_rounded,
                      size: 44,
                      color: AuraColors.highlight.withValues(alpha: 0.8),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white70,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              )
            : Chewie(controller: _chewie!),
      ),
    );
  }
}