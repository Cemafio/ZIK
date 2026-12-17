import 'dart:io' show Platform;

import 'package:aura/features/artists/domain/artist.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:media_browser/simple_media_query.dart';

import '../domain/local_track.dart';
import 'package:path/path.dart' as p;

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

  String _resolveArtist(
    ArtistDirectory directory,
    String artist,
    String albumArtist, {
    required String path,
    required String title,
  }) {
    bool isUnknown(String v) {
      final s = v.trim().toLowerCase();
      return s.isEmpty ||
          s == '<unknown>' ||
          s == 'unknown' ||
          s == 'unknown artist';
    }

    // 1. Affectation manuelle : priorité absolue.
    final manual = directory.forPath(path);
    if (manual != null) return manual.name;

    // 2. Le tag artiste ou album artist correspond à un profil.
    final byTag = directory.match(artist) ?? directory.match(albumArtist);
    if (byTag != null) return byTag.name;

    // 3. Le titre ou le nom du fichier contient le nom d'un profil.
    final byText = directory.matchInText(
      '$title ${p.basenameWithoutExtension(path)}',
    );
    if (byText != null) return byText.name;

    // 4. Le dossier contient le nom d'un profil.
    final byFolder = directory.matchInText(p.basename(p.dirname(path)));
    if (byFolder != null) return byFolder.name;

    // 5. Aucun profil trouvé : on garde les tags s'ils existent.
    if (!isUnknown(artist)) return artist.trim();
    if (!isUnknown(albumArtist)) return albumArtist.trim();
    return 'Unknown artist';
  }

Future<List<LocalTrack>> scan({ArtistDirectory? directory}) async {
  final profiles = directory ?? ArtistDirectory.empty;
  if (Platform.isAndroid) {
    final rows = await _androidChannel
      .invokeListMethod<dynamic>('queryLocalAudio')
      .timeout(const Duration(seconds: 20));

    return (rows ?? const <dynamic>[])
      .map((row) => Map<Object?, Object?>.from(row as Map))
      .where((row) => (row['path'] as String? ?? '').isNotEmpty)
      .map((row) {
        final artist = (row['artist'] as String? ?? '').trim();
        final albumArtist = (row['albumArtist'] as String? ?? '').trim();
        final title = (row['title'] as String? ?? '').trim();

        return LocalTrack(
          id: row['id'] as int? ?? 0,
          title: title
            .ifEmpty('Unknown title'),
          // Bloc Android
          artist: _resolveArtist(
            profiles,
            artist,
            albumArtist,
            path: row['path'] as String,
            title: (row['title'] as String? ?? '').trim(),
          ),

          album: (row['album'] as String? ?? '')
              .trim()
              .ifEmpty('Unknown album'),
          albumArtist: albumArtist.isEmpty ? null : albumArtist,
          duration: Duration(
            milliseconds: row['duration'] as int? ?? 0,
          ),
          path: row['path'] as String,
          genre: row['genre'] as String?,
          dateAdded: switch (row['dateAdded']) {
            final int seconds => DateTime.fromMillisecondsSinceEpoch(
                seconds * 1000,
              ),
            _ => null,
          },
          artworkPath: row['artworkPath'] as String?,
        );
      })          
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
        artist: _resolveArtist(
          profiles,
          item.artist,
          '',
          path: item.data,
          title: item.title,
        ),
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
