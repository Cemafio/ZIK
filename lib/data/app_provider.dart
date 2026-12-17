import 'package:aura/features/artists/data/artist_repository.dart';
import 'package:aura/features/artists/domain/artist.dart';
import 'package:aura/features/library/data/local_music_repository.dart';
import 'package:aura/features/library/domain/local_track.dart';
import 'package:aura/features/video/local_video.dart';
import 'package:aura/features/video/local_video_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final musicListProvider = FutureProvider<List<LocalTrack>>((ref) async {
  ref.keepAlive();   // ← empêche le dispose automatique

  ArtistDirectory directory = ArtistDirectory.empty;
  late final ArtistRepository artistRepository = ArtistRepository();

  try {
    directory = await artistRepository.directory();
  } catch (e, s) {
    debugPrint('AURA artist profiles failed: $e\n$s');
  }

  final repository = LocalMusicRepository();
  return await repository.scan(directory: directory);
});

final videoListProvider = FutureProvider<List<LocalVideo>>((ref) async {
  ref.keepAlive(); // ← important : garde les données en mémoire

  print('Reload videoListProvider'); // pour debug, tu pourras le retirer

  final repository = LocalVideoRepository();
  return await repository.scan();
});

final artistDirectoryProvider = FutureProvider<ArtistDirectory>((ref) async {
  ref.keepAlive();
  try {
    return await ArtistRepository().directory();
  } catch (_) {
    return ArtistDirectory.empty;
  }
});