import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ListeningHistoryController extends ChangeNotifier {
  ListeningHistoryController._();

  static final instance = ListeningHistoryController._();
  static const _recentKey = 'aura.recent_track_ids';
  static const _playsKey = 'aura.track_play_counts';

  final List<int> _recentTrackIds = [];
  final Map<int, int> _playCounts = {};
  Future<void>? _loading;

  List<int> get recentTrackIds => List.unmodifiable(_recentTrackIds);
  int playCount(int id) => _playCounts[id] ?? 0;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _recentTrackIds
      ..clear()
      ..addAll(
        (prefs.getStringList(_recentKey) ?? const <String>[])
            .map(int.tryParse)
            .whereType<int>(),
      );
    _playCounts
      ..clear()
      ..addAll(
        Map.fromEntries(
          (prefs.getStringList(_playsKey) ?? const <String>[])
              .map((entry) {
                final parts = entry.split(':');
                return parts.length == 2
                    ? MapEntry(
                        int.tryParse(parts[0]) ?? -1,
                        int.tryParse(parts[1]) ?? 0,
                      )
                    : const MapEntry(-1, 0);
              })
              .where((entry) => entry.key >= 0),
        ),
      );
    notifyListeners();
  }

  Future<void> record(int trackId) async {
    await load();
    _recentTrackIds
      ..remove(trackId)
      ..insert(0, trackId);
    if (_recentTrackIds.length > 100) {
      _recentTrackIds.removeRange(100, _recentTrackIds.length);
    }
    _playCounts.update(trackId, (count) => count + 1, ifAbsent: () => 1);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _recentKey,
      _recentTrackIds.map((id) => '$id').toList(growable: false),
    );
    await prefs.setStringList(
      _playsKey,
      _playCounts.entries
          .map((entry) => '${entry.key}:${entry.value}')
          .toList(),
    );
  }
}
