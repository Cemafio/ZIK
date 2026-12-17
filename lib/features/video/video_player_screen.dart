import 'dart:io';

import 'package:aura/features/video/local_video.dart';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';


/// Lecteur vidéo (video_player + chewie : contrôles, barre de progression,
/// plein écran). Enchaîne automatiquement sur la vidéo suivante de la liste.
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

    // On laisse l'arbre se reconstruire avant de libérer les anciens
    // contrôleurs, sinon Chewie lirait un contrôleur déjà détruit.
    await WidgetsBinding.instance.endOfFrame;
    oldChewie?.dispose();
    await oldVideo?.dispose();

    final controller = VideoPlayerController.file(File(widget.videos[index].path));
    try {
      await controller.initialize();
    } catch (e, s) {
      debugPrint('Lecture vidéo impossible : $e\n$s');
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Impossible de lire cette vidéo.\nLe format n’est peut-être pas pris en charge.';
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
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          _current.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          IconButton(
            tooltip: 'Précédente',
            onPressed: hasPrevious && !_loading ? () => _open(_index - 1) : null,
            icon: const Icon(Icons.skip_previous_rounded),
          ),
          IconButton(
            tooltip: 'Suivante',
            onPressed: hasNext && !_loading ? () => _open(_index + 1) : null,
            icon: const Icon(Icons.skip_next_rounded),
          ),
        ],
      ),
      body: Center(
        child: _loading
            ? const CircularProgressIndicator()
            : _error != null
            ? Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              )
            : Chewie(controller: _chewie!),
      ),
    );
  }
}