import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class UserPlaylist {
  const UserPlaylist({
    required this.id,
    required this.name,
    required this.trackIds,
  });

  final String id;
  final String name;
  final List<int> trackIds;

  UserPlaylist copyWith({String? name, List<int>? trackIds}) => UserPlaylist(
    id: id,
    name: name ?? this.name,
    trackIds: trackIds ?? this.trackIds,
  );
}

class PlaylistController extends ChangeNotifier {
  PlaylistController._();

  static final instance = PlaylistController._();
  static const _storageKey = 'aura.playlists.v1';

  final List<UserPlaylist> _playlists = [];
  Future<void>? _loading;

  List<UserPlaylist> get playlists => List.unmodifiable(_playlists);

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_storageKey);
    if (json != null) {
      try {
        final decoded = jsonDecode(json) as List<dynamic>;
        _playlists
          ..clear()
          ..addAll(
            decoded.map((value) {
              final map = value as Map<String, dynamic>;
              return UserPlaylist(
                id: map['id'] as String,
                name: map['name'] as String,
                trackIds: (map['trackIds'] as List<dynamic>)
                    .map((id) => id as int)
                    .toList(growable: false),
              );
            }),
          );
      } on FormatException {
        _playlists.clear();
      } on TypeError {
        _playlists.clear();
      }
    }
    notifyListeners();
  }

  Future<void> create(String name) async {
    await load();
    _playlists.add(
      UserPlaylist(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: name.trim(),
        trackIds: const [],
      ),
    );
    await _save();
  }

  Future<void> rename(String id, String name) async {
    await load();
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index < 0) return;
    _playlists[index] = _playlists[index].copyWith(name: name.trim());
    await _save();
  }

  Future<void> delete(String id) async {
    await load();
    _playlists.removeWhere((playlist) => playlist.id == id);
    await _save();
  }

  Future<void> addTrack(String id, int trackId) async {
    await load();
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index < 0 || _playlists[index].trackIds.contains(trackId)) return;
    _playlists[index] = _playlists[index].copyWith(
      trackIds: [..._playlists[index].trackIds, trackId],
    );
    await _save();
  }

  Future<void> removeTrack(String id, int trackId) async {
    await load();
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index < 0) return;
    _playlists[index] = _playlists[index].copyWith(
      trackIds: _playlists[index].trackIds
          .where((id) => id != trackId)
          .toList(growable: false),
    );
    await _save();
  }

  Future<void> reorder(String id, int oldIndex, int newIndex) async {
    await load();
    final index = _playlists.indexWhere((playlist) => playlist.id == id);
    if (index < 0) return;
    final ids = [..._playlists[index].trackIds];
    if (newIndex > oldIndex) newIndex -= 1;
    final trackId = ids.removeAt(oldIndex);
    ids.insert(newIndex, trackId);
    _playlists[index] = _playlists[index].copyWith(trackIds: ids);
    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final value = _playlists
        .map(
          (playlist) => {
            'id': playlist.id,
            'name': playlist.name,
            'trackIds': playlist.trackIds,
          },
        )
        .toList(growable: false);
    await prefs.setString(_storageKey, jsonEncode(value));
    notifyListeners();
  }
}
