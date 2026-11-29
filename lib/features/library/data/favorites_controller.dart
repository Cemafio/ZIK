import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores favorite track IDs on this device.
class FavoritesController extends ChangeNotifier {
  FavoritesController._();

  static final instance = FavoritesController._();
  static const _storageKey = 'aura.favorite_track_ids';

  final Set<int> _trackIds = {};
  Future<void>? _loading;

  Set<int> get trackIds => Set.unmodifiable(_trackIds);
  bool contains(int trackId) => _trackIds.contains(trackId);

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final preferences = await SharedPreferences.getInstance();
    _trackIds
      ..clear()
      ..addAll(
        (preferences.getStringList(_storageKey) ?? const <String>[])
            .map(int.tryParse)
            .whereType<int>(),
      );
    notifyListeners();
  }

  Future<void> toggle(int trackId) async {
    await load();
    if (!_trackIds.add(trackId)) _trackIds.remove(trackId);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      _storageKey,
      _trackIds.map((id) => id.toString()).toList(growable: false),
    );
  }
}
