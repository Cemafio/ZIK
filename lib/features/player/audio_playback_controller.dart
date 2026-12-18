import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:aura/features/equaliseur/equaliseur_controler.dart';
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

    // 🔧 FIX: régénération du shuffle en fin de cycle "repeat all".
    player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed &&
          _isShuffled &&
          player.loopMode == LoopMode.all) {
        _regenerateShuffleAndRestart();
      }
    });

    _publishPlaybackState();
  }

  static final instance = AudioPlaybackController._();
  bool _isTransitioning = false;

  // ---------------------------------------------------------------------------
  // État interne
  // ---------------------------------------------------------------------------

  final AudioPlayer player = AudioPlayer(
    audioPipeline: EqualizerController.instance.pipeline,
  );
  final StreamController<List<LocalTrack>> _queueChanges =
      StreamController<List<LocalTrack>>.broadcast();

  /// File active (celle que le player joue réellement).
  List<LocalTrack> _queue = const [];

  /// Ordre original avant activation du shuffle. Sert à revenir en arrière
  /// quand l'utilisateur désactive le shuffle.
  List<LocalTrack> _unshuffledQueue = const [];

  bool _isShuffled = false;

  /// 🔧 FIX: flag pour éviter les régénérations concurrentes.
  bool _regenerating = false;

  int? _selectedTrackIndex;
  ConcatenatingAudioSource? _queueSource;
  Timer? _sleepTimer;
  Duration? _sleepTimerDuration;

  final StreamController<bool> _shuffleChanges =
      StreamController<bool>.broadcast();

  // ---------------------------------------------------------------------------
  // Getters / streams publics
  // ---------------------------------------------------------------------------

  List<LocalTrack> get trackQueue => _queue;
  int? get selectedTrackIndex => _selectedTrackIndex;
  Stream<List<LocalTrack>> get trackQueueStream => _queueChanges.stream;
  Stream<bool> get shuffleStream => _shuffleChanges.stream;
  bool get isShuffled => _isShuffled;
  Duration? get sleepTimerDuration => _sleepTimerDuration;

  LocalTrack? get currentTrack {
    final index = player.currentIndex ?? _selectedTrackIndex;
    return index != null && index >= 0 && index < _queue.length
        ? _queue[index]
        : null;
  }

  // ---------------------------------------------------------------------------
  // Shuffle
  // ---------------------------------------------------------------------------

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final shouldShuffle = shuffleMode == AudioServiceShuffleMode.all;
    if (shouldShuffle == _isShuffled) return;

    if (_queue.isEmpty) {
      _isShuffled = shouldShuffle;
      _shuffleChanges.add(_isShuffled);
      await super.setShuffleMode(shuffleMode);
      _publishPlaybackState();
      return;
    }

    // 🔧 On masque les états transitoires pendant la transition
    _isTransitioning = true;
    try {
      final activeTrackId = currentTrack?.id;
      final position = player.position;
      final wasPlaying = player.playing;

      if (shouldShuffle) {
        await player.setLoopMode(LoopMode.off);
        _unshuffledQueue = List.from(_queue);
        final shuffled = List<LocalTrack>.from(_queue)..shuffle();
        _isShuffled = true;
        await _applyQueue(shuffled, activeTrackId, position, wasPlaying);
      } else {
        _isShuffled = false;
        await _applyQueue(
          _unshuffledQueue,
          activeTrackId,
          position,
          wasPlaying,
        );
      }

      _shuffleChanges.add(_isShuffled);
    } finally {
      _isTransitioning = false;
    }

    await super.setShuffleMode(shuffleMode);
    _publishPlaybackState(); // 🔧 publish uniquement l'état final
  }

  Future<void> toggleShuffle() async {
    await setShuffleMode(
      _isShuffled ? AudioServiceShuffleMode.none : AudioServiceShuffleMode.all,
    );
  }

  /// 🔧 FIX: flag `_regenerating` pour éviter les appels concurrents
  /// (le stream `processingState` peut émettre `completed` plusieurs fois).
  Future<void> _regenerateShuffleAndRestart() async {
    if (_regenerating || _unshuffledQueue.isEmpty) return;
    _regenerating = true;
    try {
      final shuffled = List<LocalTrack>.from(_unshuffledQueue)..shuffle();
      await _applyQueue(shuffled, null, Duration.zero, true);
    } finally {
      _regenerating = false;
    }
  }

  /// 🔧 FIX: guard file vide + reconstruction du player.
  Future<void> _applyQueue(
    List<LocalTrack> newQueue,
    int? activeTrackId,
    Duration position,
    bool wasPlaying,
  ) async {
    if (newQueue.isEmpty) {
      _queue = const [];
      _queueSource = null;
      _queueChanges.add(_queue);
      queue.add(const []);
      return;
    }

    _queue = List.unmodifiable(newQueue);
    _queueChanges.add(_queue);

    final source = ConcatenatingAudioSource(
      children: _queue
          .map((track) => AudioSource.uri(Uri.file(track.path)))
          .toList(growable: false),
      // 🔧 Ne prépare que le morceau courant, pas les N autres
      useLazyPreparation: true,
    );
    _queueSource = source;

    final newIndex = activeTrackId == null
        ? 0
        : _queue
              .indexWhere((t) => t.id == activeTrackId)
              .clamp(0, _queue.length - 1);

    // 🔧 Position dans le même appel → pas de seek() séparé
    await player.setAudioSource(
      source,
      initialIndex: newIndex,
      initialPosition: position,
    );

    if (wasPlaying) await player.play();

    _selectedTrackIndex = newIndex;
    queue.add(_queue.map(_toMediaItem).toList(growable: false));
  }
  // ---------------------------------------------------------------------------
  // Lecture / file
  // ---------------------------------------------------------------------------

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

    // 🔧 FIX: reset complet de l'état shuffle à chaque nouvelle file.
    _isShuffled = false;
    _unshuffledQueue = const [];
    _shuffleChanges.add(false);
    await super.setShuffleMode(AudioServiceShuffleMode.none);

    _queue = List.unmodifiable(tracks);
    _selectedTrackIndex = index;
    _queueChanges.add(_queue);
    queue.add(_queue.map(_toMediaItem).toList(growable: false));

    final source = ConcatenatingAudioSource(
      children: _queue
          .map((track) => AudioSource.uri(Uri.file(track.path)))
          .toList(growable: false),
      useLazyPreparation: true, // 🔧 FIX: évite le lag sur les longues files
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

    // 🔧 FIX: sync avec l'ordre original si shuffle actif, sinon la track
    // "disparaîtrait" de `_unshuffledQueue` au prochain unshuffle.
    if (_isShuffled) {
      _unshuffledQueue = [..._unshuffledQueue, track];
    }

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
  Future<void> setPlaybackSpeed(double speed) => setSpeed(speed);

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) => player
      .setLoopMode(switch (repeatMode) {
        AudioServiceRepeatMode.one => LoopMode.one,
        AudioServiceRepeatMode.all ||
        AudioServiceRepeatMode.group => LoopMode.all,
        AudioServiceRepeatMode.none => LoopMode.off,
      })
      .then((_) => _publishPlaybackState());

  // ---------------------------------------------------------------------------
  // Mutations de la file (reorder / remove / clear)
  // ---------------------------------------------------------------------------

  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    // 🔧 FIX: le reorder n'a pas de sens en shuffle (l'index shuffle ne
    // correspond pas à l'index original). On refuse proprement.
    if (_isShuffled) return;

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
    final removedTrack = _queue[index];

    await source.removeAt(index);
    final updated = [..._queue]..removeAt(index);
    _queue = List.unmodifiable(updated);

    // 🔧 FIX: sync avec l'ordre original si shuffle actif.
    if (_isShuffled) {
      _unshuffledQueue = _unshuffledQueue
          .where((t) => t.id != removedTrack.id)
          .toList(growable: false);
    }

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

  // ---------------------------------------------------------------------------
  // Sleep timer
  // ---------------------------------------------------------------------------

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimerDuration = duration;
    if (duration == null) return;
    _sleepTimer = Timer(duration, () {
      _sleepTimerDuration = null;
      player.pause();
    });
  }

  // ---------------------------------------------------------------------------
  // Conversion + publication d'état
  // ---------------------------------------------------------------------------

  MediaItem _toMediaItem(LocalTrack track) => MediaItem(
    id: track.id.toString(),
    title: track.title,
    artist: track.artist,
    album: track.album,
    duration: track.duration,
    artUri: track.artworkPath == null ? null : Uri.file(track.artworkPath!),
  );

  void _publishPlaybackState() {
    if (_isTransitioning)
      return; // ← supprime les émissions pendant la transition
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
        shuffleMode: _isShuffled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }

  /// 🔧 FIX: ne propose plus `LoopMode.one` quand le shuffle est actif,
  /// sinon la piste courante boucle à l'infini au lieu de progresser.
  Future<void> cycleRepeatMode() async {
    final current = player.loopMode;
    final next = switch (current) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => _isShuffled ? LoopMode.off : LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await player.setLoopMode(next);
    _publishPlaybackState();
  }
}
