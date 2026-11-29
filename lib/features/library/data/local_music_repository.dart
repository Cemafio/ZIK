import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:media_browser/simple_media_query.dart';

import '../domain/local_track.dart';

class LocalMusicRepository {
  LocalMusicRepository({SimpleMediaQuery? mediaQuery})
    : _mediaQuery = mediaQuery ?? SimpleMediaQuery();

  final SimpleMediaQuery _mediaQuery;
  static const _androidChannel = MethodChannel('aura/local_music');

  Future<bool> hasLibraryPermission() async {
    if (Platform.isAndroid) {
      final permission = await _androidAudioPermission();
      return (await permission.status).isGranted;
    }
    return _mediaQuery.hasPermission(MediaType.audio);
  }

  Future<bool> requestLibraryPermission() async {
    if (Platform.isAndroid) {
      final permission = await _androidAudioPermission();
      return (await permission.request()).isGranted;
    }
    return _mediaQuery.requestPermission(MediaType.audio);
  }

  Future<bool> isPermanentlyDenied() async {
    if (!Platform.isAndroid) return false;
    final permission = await _androidAudioPermission();
    return (await permission.status).isPermanentlyDenied;
  }

  Future<Permission> _androidAudioPermission() async {
    // Keep permission discovery independent from media_browser. Its device
    // info call can stall before the Library has a chance to show its CTA.
    final sdk = await _androidChannel
        .invokeMethod<int>('getAndroidSdk')
        .timeout(const Duration(seconds: 3));
    if (sdk == null) {
      throw StateError('Android SDK version is unavailable.');
    }
    return sdk >= 33 ? Permission.audio : Permission.storage;
  }

  Future<List<LocalTrack>> scan() async {
    if (Platform.isAndroid) {
      final rows = await _androidChannel
          .invokeListMethod<dynamic>('queryLocalAudio')
          .timeout(const Duration(seconds: 20));
      return (rows ?? const <dynamic>[])
          .map((row) => Map<Object?, Object?>.from(row as Map))
          .where((row) => (row['path'] as String? ?? '').isNotEmpty)
          .map(
            (row) => LocalTrack(
              id: row['id'] as int? ?? 0,
              title: (row['title'] as String? ?? '').trim().ifEmpty(
                'Unknown title',
              ),
              artist: (row['artist'] as String? ?? '').trim().ifEmpty(
                'Unknown artist',
              ),
              album: (row['album'] as String? ?? '').trim().ifEmpty(
                'Unknown album',
              ),
              duration: Duration(milliseconds: row['duration'] as int? ?? 0),
              path: row['path'] as String,
              genre: row['genre'] as String?,
              dateAdded: switch (row['dateAdded']) {
                final int seconds => DateTime.fromMillisecondsSinceEpoch(
                  seconds * 1000,
                ),
                _ => null,
              },
              artworkPath: row['artworkPath'] as String?,
            ),
          )
          .toList(growable: false);
    }

    final audio = await _mediaQuery.queryAudios(
      options: const AudioQueryOptions(
        sortType: AudioSortType.title,
        sortOrder: SortOrder.ascending,
        includeMusic: true,
      ),
    );

    return audio
        .where((item) => item.data.isNotEmpty)
        .map(
          (item) => LocalTrack(
            id: item.id,
            title: item.title.trim().isEmpty
                ? item.displayName
                : item.title.trim(),
            artist: item.artist.trim().isEmpty
                ? 'Unknown artist'
                : item.artist.trim(),
            album: item.album.trim().isEmpty
                ? 'Unknown album'
                : item.album.trim(),
            duration: Duration(milliseconds: item.duration),
            path: item.data,
            artworkPath: item.artwork,
          ),
        )
        .toList(growable: false);
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
