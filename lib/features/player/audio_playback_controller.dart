import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:just_audio/just_audio.dart';

import 'listening_history_controller.dart';
import '../library/domain/local_track.dart';

/// Owns the in-app playback queue for the lifetime of the application.
class AudioPlaybackController extends BaseAudioHandler {
  AudioPlaybackController._() {
    player.currentIndexStream.listen(_recordCurrentTrack);
    player.playerStateStream.listen((_) => _publishPlaybackState());
    player.playbackEventStream.listen((_) => _publishPlaybackState());
    _publishPlaybackState();
  }

  // Files d'attente
  List<MediaItem> _linearQueue = [];
  List<MediaItem> _shuffledQueue = [];
  bool _isShuffled = false;

  // Pour suivre le cycle actuel
  int _shuffleCycle = 0;
  final Map<int, Set<int>> _playedInCycle = {}; // cy

  void _initializeQueues(List<MediaItem> items) {
    _linearQueue = List.from(items);
    _shuffledQueue = List.from(items)..shuffle();
    _playedInCycle.clear();
    _shuffleCycle = 0;
    _playedInCycle[0] = {};
    _loadActiveQueue();
    _setupShuffleCycleListener();
  }

  Future<void> _loadActiveQueue({int? initialIndex}) async {
    final targetQueue = _isShuffled ? _shuffledQueue : _linearQueue;
    final sources = targetQueue
        .map((item) => AudioSource.uri(Uri.parse(item.id), tag: item))
        .toList();

    await player.setAudioSource(
      ConcatenatingAudioSource(children: sources),
      initialIndex: initialIndex,
    );

    // Met à jour la file exposée à audio_service
    queue.add(targetQueue);
  }

  @override
  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final wasShuffled = _isShuffled;
    _isShuffled = shuffleMode == AudioServiceShuffleMode.all;

    if (wasShuffled == _isShuffled) return;

    // ✅ Récupère le MediaItem courant via sequenceState
    final currentItem = player.sequenceState?.currentSource?.tag as MediaItem?;
    final currentPosition = player.position;

    await _loadActiveQueue();

    if (currentItem != null) {
      final targetQueue = _isShuffled ? _shuffledQueue : _linearQueue;
      final newIndex = targetQueue.indexWhere(
        (item) => item.id == currentItem.id,
      );
      if (newIndex != -1) {
        await player.seek(currentPosition, index: newIndex);
        if (player.playing) await player.play();
      }
    }

    await super.setShuffleMode(shuffleMode);
    _publishPlaybackState();
  }

  // À appeler une fois dans le constructeur ou l'init de ton handler
  void _setupShuffleCycleListener() {
    player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && _isShuffled) {
        _handleShuffleCycleEnd();
      }
    });
  }

  void _handleShuffleCycleEnd() {
    // Tous les morceaux du cycle actuel ont été joués
    _shuffleCycle++;
    _playedInCycle[_shuffleCycle] = {};

    // Régénère un nouvel ordre pour le cycle suivant
    _shuffledQueue = List.from(_linearQueue)..shuffle();

    // Recharge la file shuffle (sans index initial -> commence au début)
    // On attend que l'utilisateur relance, ou on enchaîne automatiquement.
    // Pour un enchaînement automatique :
    _loadActiveQueue().then((_) {
      player.play(); // Relance la lecture
    });
  }

  static final instance = AudioPlaybackController._();

  final AudioPlayer player = AudioPlayer();
  final StreamController<List<LocalTrack>> _queueChanges =
      StreamController<List<LocalTrack>>.broadcast();
  List<LocalTrack> _queue = const [];
  int? _selectedTrackIndex;
  ConcatenatingAudioSource? _queueSource;
  Timer? _sleepTimer;
  Duration? _sleepTimerDuration;

  List<LocalTrack> get trackQueue => _queue;
  int? get selectedTrackIndex => _selectedTrackIndex;
  Stream<List<LocalTrack>> get trackQueueStream => _queueChanges.stream;
  LocalTrack? get currentTrack {
    final index = player.currentIndex ?? _selectedTrackIndex;
    return index != null && index >= 0 && index < _queue.length
        ? _queue[index]
        : null;
  }

  Duration? get sleepTimerDuration => _sleepTimerDuration;

  void _recordCurrentTrack(int? index) {
    if (index == null || index < 0 || index >= _queue.length) return;
    _selectedTrackIndex = index;
    final track = _queue[index];
    mediaItem.add(_toMediaItem(track));
    unawaited(
      ListeningHistoryController.instance.record(track.id).catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        debugPrint('AURA could not save listening history: $error');
      }),
    );
  }

  Future<void> playQueue(List<LocalTrack> tracks, int index) async {
    if (tracks.isEmpty || index < 0 || index >= tracks.length) return;
    _queue = List.unmodifiable(tracks);
    _selectedTrackIndex = index;
    _queueChanges.add(_queue);
    queue.add(_queue.map(_toMediaItem).toList(growable: false));
    final source = ConcatenatingAudioSource(
      children: _queue
          .map((track) => AudioSource.uri(Uri.file(track.path)))
          .toList(growable: false),
    );
    _queueSource = source;
    await player.setAudioSource(source, initialIndex: index);
    mediaItem.add(_toMediaItem(_queue[index]));
    _publishPlaybackState();
    await player.play();
  }

  Future<void> playNext(LocalTrack track) async {
    final source = _queueSource;
    final currentIndex = player.currentIndex;
    if (source == null || currentIndex == null || _queue.isEmpty) {
      await playQueue([track], 0);
      return;
    }
    final insertIndex = currentIndex + 1;
    await source.insert(insertIndex, AudioSource.uri(Uri.file(track.path)));
    final updated = [..._queue]..insert(insertIndex, track);
    _queue = List.unmodifiable(updated);
    _queueChanges.add(_queue);
    queue.add(_queue.map(_toMediaItem).toList(growable: false));
  }

  Future<void> togglePlayback() async {
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (player.position > const Duration(seconds: 3)) {
      await player.seek(Duration.zero);
    } else {
      await player.seekToPrevious();
    }
  }

  @override
  Future<void> skipToNext() => player.seekToNext();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> stop() => player.stop();

  @override
  Future<void> skipToQueueItem(int index) =>
      player.seek(Duration.zero, index: index);

  @override
  Future<void> setSpeed(double speed) => player.setSpeed(speed);

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) => player
      .setLoopMode(switch (repeatMode) {
        AudioServiceRepeatMode.one => LoopMode.one,
        AudioServiceRepeatMode.all ||
        AudioServiceRepeatMode.group => LoopMode.all,
        AudioServiceRepeatMode.none => LoopMode.off,
      })
      .then((_) => _publishPlaybackState());

  @override
  // Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) => player
  //     .setShuffleModeEnabled(shuffleMode != AudioServiceShuffleMode.none)
  //     .then((_) => _publishPlaybackState());
  Future<void> setPlaybackSpeed(double speed) => setSpeed(speed);

  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    final source = _queueSource;
    if (source == null || oldIndex < 0 || oldIndex >= _queue.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    newIndex = newIndex.clamp(0, _queue.length - 1);
    if (oldIndex == newIndex) return;
    final activeTrackId = currentTrack?.id;
    final updated = [..._queue];
    final track = updated.removeAt(oldIndex);
    updated.insert(newIndex, track);
    _queue = List.unmodifiable(updated);
    if (activeTrackId != null) {
      _selectedTrackIndex = updated.indexWhere(
        (queuedTrack) => queuedTrack.id == activeTrackId,
      );
    }
    _queueChanges.add(_queue);
    await source.move(oldIndex, newIndex);
    queue.add(_queue.map(_toMediaItem).toList(growable: false));
  }

  Future<void> removeQueueIndex(int index) async {
    final source = _queueSource;
    if (source == null || index < 0 || index >= _queue.length) return;
    final activeIndex = player.currentIndex ?? _selectedTrackIndex;
    if (index == activeIndex) return;
    final activeTrackId = currentTrack?.id;
    await source.removeAt(index);
    final updated = [..._queue]..removeAt(index);
    _queue = List.unmodifiable(updated);
    if (activeTrackId != null) {
      _selectedTrackIndex = updated.indexWhere(
        (queuedTrack) => queuedTrack.id == activeTrackId,
      );
    }
    _queueChanges.add(_queue);
    queue.add(_queue.map(_toMediaItem).toList(growable: false));
  }

  @override
  Future<void> removeQueueItem(MediaItem mediaItem) async {
    final index = _queue.indexWhere(
      (track) => track.id.toString() == mediaItem.id,
    );
    if (index >= 0) await removeQueueIndex(index);
  }

  Future<void> clearUpcoming() async {
    final currentIndex = player.currentIndex ?? _selectedTrackIndex;
    if (currentIndex == null) return;
    for (var index = _queue.length - 1; index > currentIndex; index--) {
      await removeQueueIndex(index);
    }
  }

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimerDuration = duration;
    if (duration == null) return;
    _sleepTimer = Timer(duration, () {
      _sleepTimerDuration = null;
      player.pause();
    });
  }

  MediaItem _toMediaItem(LocalTrack track) => MediaItem(
    id: track.id.toString(),
    title: track.title,
    artist: track.artist,
    album: track.album,
    duration: track.duration,
    artUri: track.artworkPath == null ? null : Uri.file(track.artworkPath!),
  );

  void _publishPlaybackState() {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: player.playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: player.currentIndex,
        repeatMode: switch (player.loopMode) {
          LoopMode.off => AudioServiceRepeatMode.none,
          LoopMode.one => AudioServiceRepeatMode.one,
          LoopMode.all => AudioServiceRepeatMode.all,
        },
        shuffleMode: player.shuffleModeEnabled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }

  Future<void> toggleShuffle() async {
    await player.setShuffleModeEnabled(!player.shuffleModeEnabled);
  }

  Future<void> cycleRepeatMode() async {
    final next = switch (player.loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await player.setLoopMode(next);
  }
}
