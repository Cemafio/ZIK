import 'dart:io' show Platform;

import 'package:aura/features/video/local_video.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Même principe que `LocalMusicRepository` : on passe par le MethodChannel
/// natif déjà utilisé pour la musique.
class LocalVideoRepository {
  static const _channel = MethodChannel('aura/local_music');

  final Map<int, Future<String?>> _thumbnails = {};

  Future<Permission> _permission() async {
    final sdk = await _channel
        .invokeMethod<int>('getAndroidSdk')
        .timeout(const Duration(seconds: 3));
    if (sdk == null) throw StateError('Android SDK version is unavailable.');
    // Android 13+ : permission dédiée aux vidéos. Avant : stockage.
    return sdk >= 33 ? Permission.videos : Permission.storage;
  }

  // Android 14 permet à l'utilisateur de n'accorder qu'une sélection
  // ("limited") : on l'accepte aussi.
  bool _allowed(PermissionStatus status) => status.isGranted || status.isLimited;

  Future<bool> hasPermission() async =>
      _allowed(await (await _permission()).status);

  Future<bool> requestPermission() async =>
      _allowed(await (await _permission()).request());

  Future<bool> isPermanentlyDenied() async =>
      (await (await _permission()).status).isPermanentlyDenied;

  Future<List<LocalVideo>> scan() async {
    if (!Platform.isAndroid) return const [];
    final rows = await _channel
        .invokeListMethod<dynamic>('queryLocalVideo')
        .timeout(const Duration(seconds: 30));

    return (rows ?? const <dynamic>[])
        .map((row) => Map<Object?, Object?>.from(row as Map))
        .where((row) => (row['path'] as String? ?? '').isNotEmpty)
        .map((row) {
          final title = (row['title'] as String? ?? '').trim();
          final folder = (row['folder'] as String? ?? '').trim();
          final added = row['dateAdded'] as int?;
          return LocalVideo(
            id: row['id'] as int? ?? 0,
            title: title.isEmpty ? 'Vidéo sans titre' : title,
            duration: Duration(milliseconds: row['duration'] as int? ?? 0),
            path: row['path'] as String,
            size: row['size'] as int? ?? 0,
            width: row['width'] as int? ?? 0,
            height: row['height'] as int? ?? 0,
            folder: folder.isEmpty ? null : folder,
            dateAdded: added == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(added * 1000),
          );
        })
        .toList(growable: false);
  }

  /// Chemin d'une miniature JPEG (générée côté natif puis mise en cache).
  /// Le même Future est renvoyé pour une même vidéo : pas de recalcul au scroll.
  Future<String?> thumbnail(int id) => _thumbnails[id] ??= _loadThumbnail(id);

  Future<String?> _loadThumbnail(int id) async {
    try {
      return await _channel
          .invokeMethod<String>('videoThumbnail', {'id': id})
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      return null; // pas de miniature : l'interface affiche une icône
    }
  }
}