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

      final tracks = (rows ?? const <dynamic>[])
          .map((row) => Map<Object?, Object?>.from(row as Map))
          .where((row) => (row['path'] as String? ?? '').isNotEmpty)
          .map<LocalTrack?>((row) {
            // id null → entrée douteuse, on la rejette
            if (row['id'] == null) return null;

            final artist = (row['artist'] as String? ?? '').trim();
            final albumArtist = (row['albumArtist'] as String? ?? '').trim();
            final title = (row['title'] as String? ?? '').trim();

            return LocalTrack(
              id: row['id'] as int,
              title: title.ifEmpty('Unknown title'),
              artist: _resolveArtist(
                profiles,
                artist,
                albumArtist,
                path: row['path'] as String,
                title: title,
              ),
              album: (row['album'] as String? ?? '').trim().ifEmpty(
                'Unknown album',
              ),
              albumArtist: albumArtist.isEmpty ? null : albumArtist,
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
            );
          })
          .whereType<LocalTrack>() // ← jette les null + re-type en LocalTrack
          .toList(growable: false);

      return _sanitize(tracks);
    }

    final audio = await _mediaQuery.queryAudios(
      options: const AudioQueryOptions(
        sortType: AudioSortType.title,
        sortOrder: SortOrder.ascending,
        includeMusic: true,
      ),
    );

    final tracks = audio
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

    return _sanitize(tracks);
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

List<LocalTrack> _sanitize(List<LocalTrack> tracks) {
  // 1) Entrées cassées : pas de chemin ou pas de durée = inutilisable.
  final playable = tracks
      .where((t) => t.path.isNotEmpty && t.duration > Duration.zero)
      .toList(growable: false);

  // 2) Même chemin indexé 2x -> on garde la meilleure version.
  final byPath = <String, LocalTrack>{};
  for (final t in playable) {
    final prev = byPath[t.path];
    byPath[t.path] = prev == null ? t : _pickBetter(prev, t);
  }

  // 3) Même piste logique (titre + artiste + album) -> on dédoublonne.
  //    C'est ce qui supprime la copie corrompue à durée 00:00.
  final byKey = <String, LocalTrack>{};
  for (final t in byPath.values) {
    final key =
        '${t.title.trim().toLowerCase()}|'
        '${t.artist.trim().toLowerCase()}|'
        '${t.album.trim().toLowerCase()}';
    final prev = byKey[key];
    byKey[key] = prev == null ? t : _pickBetter(prev, t);
  }

  return byKey.values.toList(growable: false);
}

LocalTrack _pickBetter(LocalTrack a, LocalTrack b) {
  // 1) Durée valide > durée nulle.
  final aValid = a.duration > Duration.zero;
  final bValid = b.duration > Duration.zero;
  if (aValid != bValid) return aValid ? a : b;

  // 2) Avec pochette > sans pochette.
  final aArt = a.artworkPath?.isNotEmpty == true;
  final bArt = b.artworkPath?.isNotEmpty == true;
  if (aArt != bArt) return aArt ? a : b;

  // 3) La plus longue = probablement le fichier complet.
  if (a.duration != b.duration) return a.duration > b.duration ? a : b;

  // 4) ID MediaStore le plus récent (entrée la plus fraîche).
  return a.id >= b.id ? a : b;
}
