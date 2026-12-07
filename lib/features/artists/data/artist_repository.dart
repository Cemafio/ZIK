import 'dart:io';

import 'package:aura/data/owny_database.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/artist.dart';

class ArtistRepository {
  ArtistRepository([AppDatabase? appDatabase])
      : _appDatabase = appDatabase ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  Future<List<Artist>> all() async {
    final db = await _appDatabase.database;
    final rows = await db.query('artist_profiles', orderBy: 'name COLLATE NOCASE');
    return rows.map(Artist.fromMap).toList(growable: false);
  }

  Future<ArtistDirectory> directory() async => ArtistDirectory(await all());

  /// Crée (existing == null) ou modifie un profil.
  Future<void> save({
    Artist? existing,
    required String name,
    String aliases = '',
    String? pickedPhotoPath,
    bool removePhoto = false,
  }) async {
    final db = await _appDatabase.database;
    var photo = existing?.photoPath;
    if (removePhoto || pickedPhotoPath != null) {
      await _deleteFile(photo);
      photo = null;
    }
    if (pickedPhotoPath != null) photo = await _storePhoto(pickedPhotoPath);

    final values = <String, Object?>{
      'name': name.trim(),
      'normalized_name': ArtistDirectory.normalize(name),
      'aliases': aliases.trim(),
      'photo_path': photo,
    };
    if (existing == null) {
      values['created_at'] = DateTime.now().millisecondsSinceEpoch;
      await db.insert(
        'artist_profiles',
        values,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    } else {
      await db.update(
        'artist_profiles',
        values,
        where: 'id = ?',
        whereArgs: [existing.id],
      );
    }
  }

  Future<void> delete(Artist artist) async {
    final db = await _appDatabase.database;
    await db.delete('artist_profiles', where: 'id = ?', whereArgs: [artist.id]);
    await _deleteFile(artist.photoPath);
  }

  Future<String> _storePhoto(String sourcePath) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'artist_photos'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final target = p.join(
      dir.path,
      '${DateTime.now().millisecondsSinceEpoch}${p.extension(sourcePath)}',
    );
    await File(sourcePath).copy(target);
    return target;
  }

  Future<void> _deleteFile(String? path) async {
    if (path == null) return;
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}