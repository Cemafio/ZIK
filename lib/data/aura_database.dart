import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'aura_database.g.dart';

class ListeningHistoryEntries extends Table {
  IntColumn get trackId => integer()();
  IntColumn get playCount => integer().withDefault(const Constant(0))();
  IntColumn get lastPlayedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {trackId};
}

class FavoriteTracks extends Table {
  IntColumn get trackId => integer()();
  IntColumn get addedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {trackId};
}

class UserPlaylists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PlaylistTracks extends Table {
  TextColumn get playlistId => text()();
  IntColumn get position => integer()();
  IntColumn get trackId => integer()();

  @override
  Set<Column<Object>> get primaryKey => {playlistId, position};
}

class DatabaseMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    ListeningHistoryEntries,
    FavoriteTracks,
    UserPlaylists,
    PlaylistTracks,
    DatabaseMetadata,
  ],
)
class AuraDatabase extends _$AuraDatabase {
  AuraDatabase() : super(driftDatabase(name: 'aura'));

  static final instance = AuraDatabase();
  Future<void>? _ready;

  Future<void> initialize() => _ready ??= _initialize();

  Future<void> _initialize() async {
    try {
      await customSelect('SELECT 1').get();
      await _migrateLegacyPreferences();
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  @override
  int get schemaVersion => 1;

  Future<void> _migrateLegacyPreferences() async {
    const marker = 'shared_preferences_migrated_v1';
    final markerRows = await (select(databaseMetadata)
      ..where((row) => row.key.equals(marker))).get();
    if (markerRows.isNotEmpty) return;

    final preferences = await SharedPreferences.getInstance();
    final recentIds = (preferences.getStringList('aura.recent_track_ids') ??
            const <String>[])
        .map(int.tryParse)
        .whereType<int>()
        .toList(growable: false);
    final playCounts = <int, int>{};
    for (final entry
        in preferences.getStringList('aura.track_play_counts') ??
            const <String>[]) {
      final parts = entry.split(':');
      if (parts.length != 2) continue;
      final id = int.tryParse(parts[0]);
      final count = int.tryParse(parts[1]);
      if (id != null && count != null && id >= 0 && count > 0) {
        playCounts[id] = count;
      }
    }
    final favoriteIds = (preferences.getStringList('aura.favorite_track_ids') ??
            const <String>[])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
    final playlists = _decodeLegacyPlaylists(
      preferences.getString('aura.playlists.v1'),
    );
    final now = DateTime.now().millisecondsSinceEpoch;

    await transaction(() async {
      final stillNotMigrated = await (select(databaseMetadata)
        ..where((row) => row.key.equals(marker))).get();
      if (stillNotMigrated.isNotEmpty) return;

      await batch((batch) {
        for (final id in favoriteIds) {
          batch.insert(
            favoriteTracks,
            FavoriteTracksCompanion.insert(trackId: id, addedAt: now),
            mode: InsertMode.insertOrIgnore,
          );
        }
        for (final id in {...recentIds, ...playCounts.keys}) {
          batch.insert(
            listeningHistoryEntries,
            ListeningHistoryEntriesCompanion.insert(
              trackId: id,
              playCount: Value(playCounts[id] ?? 0),
              lastPlayedAt: now - (recentIds.indexOf(id) * 1000),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
        for (final playlist in playlists) {
          batch.insert(
            userPlaylists,
            UserPlaylistsCompanion.insert(
              id: playlist.id,
              name: playlist.name,
              createdAt: now,
            ),
            mode: InsertMode.insertOrIgnore,
          );
          for (var index = 0; index < playlist.trackIds.length; index++) {
            batch.insert(
              playlistTracks,
              PlaylistTracksCompanion.insert(
                playlistId: playlist.id,
                position: index,
                trackId: playlist.trackIds[index],
              ),
              mode: InsertMode.insertOrIgnore,
            );
          }
        }
        batch.insert(
          databaseMetadata,
          const DatabaseMetadataCompanion.insert(
            key: marker,
            value: 'done',
          ),
        );
      });
    });

    await preferences.remove('aura.recent_track_ids');
    await preferences.remove('aura.track_play_counts');
    await preferences.remove('aura.favorite_track_ids');
    await preferences.remove('aura.playlists.v1');
  }

  List<_LegacyPlaylist> _decodeLegacyPlaylists(String? json) {
    if (json == null || json.isEmpty) return const [];
    try {
      final values = jsonDecode(json);
      if (values is! List) return const [];
      return values.whereType<Map>().map((value) {
        final id = value['id'];
        final name = value['name'];
        final ids = value['trackIds'];
        if (id is! String || name is! String || ids is! List) return null;
        return _LegacyPlaylist(
          id: id,
          name: name.trim(),
          trackIds: ids.whereType<int>().toList(growable: false),
        );
      }).whereType<_LegacyPlaylist>().toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  Future<List<int>> loadRecentTrackIds() async {
    final entries = await (select(listeningHistoryEntries)
          ..where((row) => row.playCount.isBiggerThanValue(0))
          ..orderBy([(row) => OrderingTerm.desc(row.lastPlayedAt)])
          ..limit(100))
        .get();
    return entries.map((entry) => entry.trackId).toList(growable: false);
  }

  Future<Map<int, int>> loadPlayCounts() async {
    final entries = await select(listeningHistoryEntries).get();
    return {for (final entry in entries) entry.trackId: entry.playCount};
  }

  Future<void> recordPlay(int trackId, int playCount) async {
    await into(listeningHistoryEntries).insertOnConflictUpdate(
      ListeningHistoryEntriesCompanion.insert(
        trackId: trackId,
        playCount: Value(playCount),
        lastPlayedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<Set<int>> loadFavoriteTrackIds() async => (await select(
    favoriteTracks,
  ).get()).map((entry) => entry.trackId).toSet();

  Future<void> setFavorite(int trackId, bool favorite) async {
    if (favorite) {
      await into(favoriteTracks).insertOnConflictUpdate(
        FavoriteTracksCompanion.insert(
          trackId: trackId,
          addedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    } else {
      await (delete(favoriteTracks)
        ..where((row) => row.trackId.equals(trackId))).go();
    }
  }

  Future<List<_StoredPlaylist>> loadPlaylists() async {
    final rows = await customSelect(
      'SELECT p.id, p.name, t.track_id FROM user_playlists p '
      'LEFT JOIN playlist_tracks t ON t.playlist_id = p.id '
      'ORDER BY p.created_at, t.position',
      readsFrom: {userPlaylists, playlistTracks},
    ).get();
    final playlists = <String, _StoredPlaylist>{};
    for (final row in rows) {
      final id = row.read<String>('id');
      final playlist = playlists.putIfAbsent(
        id,
        () => _StoredPlaylist(id: id, name: row.read<String>('name')),
      );
      final trackId = row.data['track_id'] as int?;
      if (trackId != null) playlist.trackIds.add(trackId);
    }
    return playlists.values.toList(growable: false);
  }

  Future<void> createPlaylist(String id, String name) async {
    await into(userPlaylists).insert(
      UserPlaylistsCompanion.insert(
        id: id,
        name: name,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> renamePlaylist(String id, String name) async {
    await (update(userPlaylists)..where((row) => row.id.equals(id))).write(
      UserPlaylistsCompanion(name: Value(name)),
    );
  }

  Future<void> deletePlaylist(String id) async {
    await transaction(() async {
      await (delete(playlistTracks)
        ..where((row) => row.playlistId.equals(id))).go();
      await (delete(userPlaylists)..where((row) => row.id.equals(id))).go();
    });
  }

  Future<void> addPlaylistTrack(String id, int trackId) async {
    final existing = await (select(playlistTracks)
      ..where((row) => row.playlistId.equals(id))
      ..where((row) => row.trackId.equals(trackId))).getSingleOrNull();
    if (existing != null) return;
    final maxPosition = await customSelect(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next_position '
      'FROM playlist_tracks WHERE playlist_id = ?',
      variables: [Variable.withString(id)],
    ).getSingle();
    await into(playlistTracks).insert(
      PlaylistTracksCompanion.insert(
        playlistId: id,
        position: maxPosition.read<int>('next_position'),
        trackId: trackId,
      ),
    );
  }

  Future<void> removePlaylistTrack(String id, int trackId) async {
    await transaction(() async {
      final items = await (select(playlistTracks)
        ..where((row) => row.playlistId.equals(id))
        ..orderBy([(row) => OrderingTerm.asc(row.position)])).get();
      await (delete(playlistTracks)
        ..where((row) => row.playlistId.equals(id))).go();
      var position = 0;
      for (final item in items.where((item) => item.trackId != trackId)) {
        await into(playlistTracks).insert(
          PlaylistTracksCompanion.insert(
            playlistId: id,
            position: position++,
            trackId: item.trackId,
          ),
        );
      }
    });
  }

  Future<void> reorderPlaylistTrack(
    String id,
    int oldIndex,
    int newIndex,
  ) async {
    await transaction(() async {
      final rows = await (select(playlistTracks)
        ..where((row) => row.playlistId.equals(id))
        ..orderBy([(row) => OrderingTerm.asc(row.position)])).get();
      if (oldIndex < 0 || oldIndex >= rows.length) return;
      if (newIndex < 0 || newIndex >= rows.length) return;
      final ids = rows.map((row) => row.trackId).toList();
      final moved = ids.removeAt(oldIndex);
      ids.insert(newIndex, moved);
      await (delete(playlistTracks)
        ..where((row) => row.playlistId.equals(id))).go();
      for (var index = 0; index < ids.length; index++) {
        await into(playlistTracks).insert(
          PlaylistTracksCompanion.insert(
            playlistId: id,
            position: index,
            trackId: ids[index],
          ),
        );
      }
    });
  }
}

class _LegacyPlaylist {
  const _LegacyPlaylist({
    required this.id,
    required this.name,
    required this.trackIds,
  });

  final String id;
  final String name;
  final List<int> trackIds;
}

class _StoredPlaylist {
  _StoredPlaylist({required this.id, required this.name});

  final String id;
  final String name;
  final List<int> trackIds = [];
}
